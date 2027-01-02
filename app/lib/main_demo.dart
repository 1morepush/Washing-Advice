/// A seeded build of the app, for screenshots and for trying it without a
/// backend.
///
/// Every dependency that would reach outside the process is overridden: an
/// in-memory wardrobe instead of SQLite, prepared bytes instead of a camera,
/// and a canned scan instead of the server. Nothing else changes — the screens,
/// the state machine, the care resolution and the confidence rendering are the
/// ones that ship.
///
/// That is the payoff of putting every boundary behind an interface. The
/// screenshots in the README are of the real app, not a mock-up of it.
///
/// Run with: `flutter run -t lib/main_demo.dart -d chrome`
///
/// Published at `/Washing-Advice/demo/`, on the same origin as the real app and
/// so beside its storage. See `tool/web_site.dart` for how the page is fenced
/// off, and `tool/demo_isolation_browser_test.mjs` for the proof.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import 'core/demo_mode.dart';
import 'core/licences.dart';
import 'core/look.dart';
import 'core/providers.dart';
import 'core/router.dart';
import 'core/settings.dart';
import 'core/theme.dart';
import 'core/version_switch.dart';
import 'data/api/ai_gateway.dart';
import 'data/api/scan_dto.dart';
import 'data/api/shop_dto.dart';
import 'data/api/stain_dto.dart';
import 'data/api/style_dto.dart';
import 'data/capture/image_capture_source.dart';
import 'data/cutout/on_device_cutout.dart';
import 'data/images/memory_image_store.dart';
import 'data/weather/fake_weather_source.dart';
import 'data/weather/weather_models.dart';
import 'demo/demo_banner.dart';
import 'features/backup/backup_controller.dart';
import 'features/backup/backup_section.dart';
import 'features/backup/backup_service.dart';
import 'features/laundry/wash_timers.dart';
import 'features/settings/earlier_versions_section.dart';
import 'features/sync/sync_controller.dart';
import 'features/weather/weather_providers.dart';
import 'widgets/screen_insets_scope.dart';
import 'widgets/text_size_scope.dart';

/// Prepared in-memory seed bundle used at startup and whenever Reset is tapped.
class _DemoSeed {
  _DemoSeed({
    required this.repository,
    required this.ids,
    required this.images,
    required this.settings,
    required this.prefs,
    required this.wearHistory,
    required this.outfits,
    required this.listings,
    required this.captured,
  });

  final InMemoryWardrobeRepository repository;
  final SequentialIdGenerator ids;
  final MemoryImageStore images;
  final SettingsStore settings;
  final SharedPreferences prefs;
  final List<WardrobeEvent> wearHistory;
  final List<Outfit> outfits;
  final List<Listing> listings;
  final ScanImage captured;
}

Future<_DemoSeed> _buildSeed(
  SharedPreferences prefs,
  Map<String, Object?> encodedCutouts,
) async {
  // Always start from clean defaults so nothing from before a reset survives.
  await prefs.clear();

  final repository = InMemoryWardrobeRepository();
  final ids = SequentialIdGenerator(prefix: 'demo');
  final images = MemoryImageStore();

  // Awaited, so the wardrobe stream's first emission already has the seed in
  // it. Without this the list subscribes to an empty repository and the app
  // opens on the empty state before flicking to the real one.
  //
  // Kept as well as saved: the sample listings point at these garments'
  // photographs, which exist only once the cutouts have been stored.
  final now = DateTime.now();
  final settings = SettingsStore(prefs);
  // Keep the demo's first screen focused on the sample garments rather than
  // prompting to back up an in-memory wardrobe that resets on reload.
  await settings.setBackupCardSnoozedUntil(now.add(const Duration(days: 365)));
  final wardrobe = await _withCutouts(
    demoWardrobe(now: now),
    images,
    encodedCutouts: encodedCutouts,
    now: now,
  );
  await repository.saveAll(wardrobe);

  // A real PNG for the camera to hand back, taken from the demo cutouts.
  final captured = ScanImage(
    bytes: base64Decode(encodedCutouts['demo-jumper']! as String),
    mimeType: 'image/png',
  );

  return _DemoSeed(
    repository: repository,
    ids: ids,
    images: images,
    settings: settings,
    prefs: prefs,
    wearHistory: demoWearHistory(now: now),
    outfits: _demoOutfits(now: now),
    listings: demoListings(wardrobe, now: now.toUtc()),
    captured: captured,
  );
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerFontLicences();
  runApp(await buildDemo());
}

/// The whole demo, ready to run. Apart from [main] so a test can pump exactly
/// what is published.
@visibleForTesting
Future<Widget> buildDemo() async {
  // CRITICAL ISOLATION: swap out SharedPreferences' backing store BEFORE any
  // call to getInstance(). On the web, the default implementation reads and
  // writes the real app's `flutter.*` keys in localStorage on the same origin.
  // An in-memory store never reads or writes localStorage, and resets cleanly
  // on reload.
  SharedPreferencesStorePlatform.instance =
      InMemorySharedPreferencesStore.empty();
  final prefs = await SharedPreferences.getInstance();

  final encodedCutouts =
      jsonDecode(await rootBundle.loadString('assets/demo/cutouts.json'))
          as Map<String, Object?>;

  final initialSeed = await _buildSeed(prefs, encodedCutouts);

  return _DemoRoot(
    prefs: prefs,
    encodedCutouts: encodedCutouts,
    initialSeed: initialSeed,
  );
}

class _DemoRoot extends StatefulWidget {
  const _DemoRoot({
    required this.prefs,
    required this.encodedCutouts,
    required this.initialSeed,
  });

  final SharedPreferences prefs;
  final Map<String, Object?> encodedCutouts;
  final _DemoSeed initialSeed;

  @override
  State<_DemoRoot> createState() => _DemoRootState();
}

class _DemoRootState extends State<_DemoRoot> {
  late _DemoSeed _seed = widget.initialSeed;
  int _generation = 0;

  Future<void> _reset() async {
    final fresh = await _buildSeed(widget.prefs, widget.encodedCutouts);
    if (!mounted) return;
    setState(() {
      _seed = fresh;
      _generation++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final seed = _seed;
    return KeyedSubtree(
      key: ValueKey(_generation),
      child: ProviderScope(
        overrides: [
          isDemoModeProvider.overrideWithValue(true),
          // Prevent any code path from accidentally opening the real
          // IndexedDB/OPFS database shared with the main app on this origin.
          databaseProvider.overrideWith(
            (ref) => throw UnsupportedError(
              'The demo build uses in-memory storage only.',
            ),
          ),
          // Never probe navigator.storage.persisted() for the real origin.
          storagePersistedProvider.overrideWith((ref) async => null),
          // Disable "Use an earlier version" (fetches versions.json and writes
          // the real app's pinned-version key to localStorage).
          versionSwitcherProvider.overrideWithValue(const NoVersionSwitcher()),
          // Disable sync and backups so neither touches the network or the
          // real database.
          syncControllerProvider.overrideWith(_DemoSyncController.new),
          backupControllerProvider.overrideWith(_DemoBackupController.new),
          // Guard the weather HTTP client so nothing can reach Open-Meteo even
          // if weatherSourceProvider were bypassed.
          weatherHttpClientProvider.overrideWith(
            (ref) => throw UnsupportedError(
              'The demo build makes no network requests.',
            ),
          ),
          imageStoreProvider.overrideWithValue(seed.images),
          wardrobeRepositoryProvider.overrideWithValue(seed.repository),
          // Two months of outfits, so the calendar shows what it looks like in
          // use rather than its empty state.
          eventLogProvider.overrideWithValue(
            InMemoryEventLog(seed.wearHistory),
          ),
          // Two saved outfits, one already worn a few times, so the Saved tab
          // shows what it looks like in use rather than its empty state.
          outfitRepositoryProvider.overrideWithValue(
            InMemoryOutfitRepository(seed.outfits),
          ),
          // Three listings, one in each state, so the Sell tab shows what it
          // looks like in use rather than its empty state.
          listingRepositoryProvider.overrideWithValue(
            InMemoryListingRepository(seed.listings),
          ),
          idGeneratorProvider.overrideWithValue(seed.ids),
          aiGatewayProvider.overrideWithValue(_CannedGateway()),
          imageCaptureProvider.overrideWithValue(
            FixedImageCaptureSource([seed.captured]),
          ),
          settingsStoreProvider.overrideWithValue(seed.settings),
          lookProvider.overrideWith((ref) => seed.settings.look),
          savedWashTimersProvider.overrideWithValue(seed.settings.washTimers),
          // A canned place and forecast, so the Outfits tab shows its weather
          // line and reasons without the network. A cool, wet London day, in
          // Celsius whatever the browser's locale says.
          weatherSourceProvider.overrideWithValue(FakeWeatherSource()),
          weatherOnProvider.overrideWith((ref) => true),
          weatherPlaceProvider.overrideWith((ref) => demoPlace),
          temperatureUnitProvider.overrideWith((ref) => WeatherUnit.celsius),
          backendUrlProvider.overrideWith((ref) => 'http://demo.invalid'),
          // A machine, so the plan names real programmes rather than stating
          // abstract requirements. Both paths ship; this is the interesting one.
          washerBrandProvider.overrideWith((ref) => 'Bosch'),
          dryerBrandProvider.overrideWith((ref) => 'Bosch'),
        ],
        child: _DemoApp(onReset: _reset),
      ),
    );
  }
}

/// Keeps Sync strictly off in the demo — never constructs `HttpSyncRemote`.
class _DemoSyncController extends SyncController {
  _DemoSyncController(super.ref) {
    state = const SyncOff();
  }

  @override
  Future<bool> run() async {
    state = const SyncFailed(
      'Sync is not available in the demo. Run the app with your own server to '
      'sync between devices.',
      isRetryable: false,
    );
    return false;
  }

  @override
  Future<void> setToken(String? token) async {
    state = const SyncFailed(
      'Sync is not available in the demo, so no token was saved.',
      isRetryable: false,
    );
  }
}

/// Keeps Backup strictly in-memory-safe so it never opens `databaseProvider`.
class _DemoBackupController extends BackupController {
  _DemoBackupController(super.ref);

  static const _notice = BackupNotice(
    'Not available in the demo',
    detail:
        'The demo uses an in-memory sample wardrobe that resets on reload. '
        'Run the real app to save or restore backups.',
  );

  @override
  Future<void> save() async {
    state = const BackupState(notice: _notice);
  }

  @override
  Future<ChosenBackup?> choose() async {
    state = const BackupState(notice: _notice);
    return null;
  }

  @override
  Future<RestoreOutcome?> restore(OpenedBackup backup, RestoreMode mode) async {
    state = const BackupState(notice: _notice);
    return null;
  }
}

/// Never loads ONNX Runtime Web or downloads model weights in the demo.
class _NoOpOnDeviceCutter implements OnDeviceCutter {
  const _NoOpOnDeviceCutter();

  @override
  Future<Uint8List?> cut(Uint8List imageBytes) async => null;
}

class _DemoApp extends ConsumerStatefulWidget {
  const _DemoApp({required this.onReset});

  final VoidCallback onReset;

  @override
  ConsumerState<_DemoApp> createState() => _DemoAppState();
}

/// Off only for `tool/screenshots.mjs`, whose pictures are of the app.
const _showBanner = bool.fromEnvironment('DEMO_BANNER', defaultValue: true);

class _DemoAppState extends ConsumerState<_DemoApp> {
  // Built once, here, and not in `build`. Choosing an appearance rebuilds this
  // widget, and a router made fresh each time would send whoever was on the
  // Settings screen choosing it back to the wardrobe.
  late final GoRouter _router = buildRouter();
  bool _showTourStrip = true;
  bool _tourOpen = false;

  /// The browser hands the page its focus before the first layout, and Flutter
  /// then measures whatever could take it. The banner's buttons are the only
  /// ones there that early, and have no size yet, so they wait one frame.
  bool _bannerTakesFocus = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() => _bannerTakesFocus = true);
    });
  }

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appearance = ref.watch(appearanceProvider);
    final look = ref.watch(lookProvider);

    return MaterialApp.router(
      title: 'Washing Advice — Interactive Demo',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(look),
      darkTheme: appearance.darkThemeFor(look),
      themeMode: appearance.themeMode,
      // Banner lives above the routed app so it never covers controls, and
      // clears the top safe area padding once consumed by the banner itself.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return TextSizeScope(
          scale: look.text.scale,
          child: ScreenInsetsScope(
            // The banner and the tour sit outside the app's Navigator, so the
            // tooltips on their buttons need an overlay of their own.
            child: Overlay.wrap(
              child: Stack(
                children: [
                  Column(
                    children: [
                      if (_showBanner)
                        ExcludeFocus(
                          excluding: !_bannerTakesFocus,
                          child: DemoBanner(
                            // A short screen needs the height for the app; the
                            // Tour button offers the same places.
                            showTourStrip:
                                _showTourStrip && mq.size.height >= 700,
                            onDismissTourStrip: () =>
                                setState(() => _showTourStrip = false),
                            onOpenTour: () => setState(() => _tourOpen = true),
                            onReset: widget.onReset,
                            onNavigate: (route) => _router.go(route),
                          ),
                        ),
                      Expanded(
                        child: MediaQuery(
                          data: mq.copyWith(
                            padding: mq.padding.copyWith(top: 0),
                          ),
                          // A page hides what was drawn before it from screen
                          // readers, up to the nearest container. Without one of
                          // its own here that is the banner, on every page.
                          child: Semantics(container: true, child: child),
                        ),
                      ),
                    ],
                  ),
                  if (_tourOpen)
                    DemoTourOverlay(
                      onClose: () => setState(() => _tourOpen = false),
                      onNavigate: (route) => _router.go(route),
                      onReset: widget.onReset,
                    ),
                ],
              ),
            ),
          ),
        );
      },
      routerConfig: _router,
    );
  }
}

/// Attaches the prepared cutouts to the seeded items.
///
/// The shapes behind these were drawn rather than photographed — there are no
/// garments in a build container — but the *cutouts* were produced by running
/// the shipping `BorderSampledRemover` over those drawings. What the wardrobe
/// list shows is this project's actual background removal, not an illustration
/// of it. See `server/tools/make_demo_cutouts.py`.
Future<List<WardrobeItem>> _withCutouts(
  List<WardrobeItem> items,
  MemoryImageStore images, {
  Map<String, Object?>? encodedCutouts,
  DateTime? now,
}) async {
  final Map<String, Object?> encoded =
      encodedCutouts ??
      jsonDecode(await rootBundle.loadString('assets/demo/cutouts.json'))
          as Map<String, Object?>;

  final capturedAt = now ?? DateTime.now();

  return [
    for (final item in items)
      if (encoded[item.id.value] case final String base64Png)
        item.copyWith(
          photos: PhotoSet([
            ItemPhoto(
              // The source photograph would sit here on a real device. The
              // demo has only the cutout, so both point at it — which is also
              // what a rescan of a lost original would leave behind.
              uri: await images.save(
                base64Decode(base64Png),
                name: '${item.id.value}-front',
              ),
              cutoutUri: await images.save(
                base64Decode(base64Png),
                name: '${item.id.value}-front-cutout',
              ),
              role: PhotoRole.front,
              capturedAt: capturedAt,
            ),
          ]),
        )
      else
        item,
  ];
}

/// Answers every backend call locally without touching the network or ONNX.
class _CannedGateway extends AiGateway {
  _CannedGateway()
    : super(
        baseUrl: Uri.parse('http://demo.invalid/'),
        onDevice: const _NoOpOnDeviceCutter(),
      );

  /// A stubborn mark, answered the way a model really would.
  ///
  /// Deliberately proposes a hot chlorine soak. The demo's charcoal jumper is
  /// wool and must not be bleached, so this is what makes the vetting visible
  /// rather than theoretical — the screen shows one step and two refusals.
  @override
  Future<StainAdvice> adviseOnStain({
    required String substance,
    required String fabric,
    required String care,
    String? color,
    String? note,
    ScanImage? photo,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));

    return const StainAdvice(
      identifiedAs: 'a tannin stain',
      steps: [
        TreatmentStep(
          instruction:
              'Blot the mark with a clean dry cloth, working from '
              'the outside in.',
          because: 'Working inward keeps it from spreading into clean fabric.',
          abrades: true,
        ),
        TreatmentStep(
          instruction: 'Rinse the back of the fabric under a cold tap.',
          because:
              'Pushing from behind lifts the stain out rather than '
              'through.',
          temperatureC: 20,
        ),
        TreatmentStep(
          instruction:
              'Soak in hot water with household bleach for 20 '
              'minutes.',
          because:
              'The general-purpose answer for a mark that will not '
              'shift.',
          temperatureC: 60,
          bleach: BleachUse.chlorine,
        ),
        TreatmentStep(
          instruction:
              'Wash as normal and check the mark before it goes '
              'anywhere near heat.',
          because:
              'Heat sets whatever is left, and a dryer makes it '
              'permanent.',
          isMachineWash: true,
        ),
      ],
    );
  }

  /// The streaming form, which is what the screen actually calls.
  ///
  /// Built from [adviseOnStain] rather than duplicating its steps, so the two
  /// cannot drift. The delay between steps is deliberate: the point of this
  /// flow is that the first instruction is readable before the last one has
  /// been written, and a double that answered instantly would demonstrate the
  /// opposite.
  @override
  Stream<StainStreamEvent> streamStainAdvice({
    required String substance,
    required String fabric,
    required String care,
    String? color,
    String? note,
    ScanImage? photo,
  }) async* {
    final advice = await adviseOnStain(
      substance: substance,
      fabric: fabric,
      care: care,
      color: color,
      note: note,
      photo: photo,
    );

    if (advice.identifiedAs case final String identified) {
      yield StainIdentified(identified);
    }
    for (final step in advice.steps) {
      await Future<void>.delayed(const Duration(milliseconds: 350));
      yield StainStep(step);
    }
    yield const StainDone();
  }

  @override
  Future<ShopReading?> readShopPage(Uri link) async => ShopReading(
    garment: await scanGarment(const []),
    name: 'Merino crew sweater',
    price: 49.90,
    currency: 'USD',
  );

  @override
  Future<GarmentScanResult> scanGarment(List<ScanImage> images) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));

    lastDiagnostics = ScanDiagnostics(
      stagesRun: const ['knowledge-cache', 'gemini'],
      stageAnswered: 'gemini',
      elapsedMs: 486,
    );

    return GarmentScanResult(
      type: Confident(
        ItemType.sweater,
        confidence: 0.93,
        source: Provenance.aiInference,
      ),
      colors: Confident(
        ColorPalette([ItemColor.fromHex('#6E7B8B', name: 'Slate')]),
        confidence: 0.89,
        source: Provenance.aiInference,
      ),
      // Deliberately mid-confidence. This is the case the review screen exists
      // for: the fabric drives the care, and the model is not sure of it.
      composition: Confident(
        FabricComposition(const {Fiber.wool: 70, Fiber.polyester: 30}),
        confidence: 0.58,
        source: Provenance.aiInference,
      ),
      brand: Confident(
        'Uniqlo',
        confidence: 0.71,
        source: Provenance.aiInference,
      ),
      suggestedName: 'Slate wool jumper',
    );
  }

  @override
  Future<PileScanResult> scanPile(ScanImage image) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));

    lastDiagnostics = ScanDiagnostics(
      stagesRun: const ['knowledge-cache', 'gemini'],
      stageAnswered: 'gemini',
      elapsedMs: 1240,
    );

    // Readings of garments the demo wardrobe already holds, so the matcher
    // recognises them and the plan is built from their *stored* care rather
    // than from these crumpled-in-a-heap readings. That is the whole argument
    // for building this on a wardrobe.
    DetectedItem seen(
      ItemType type,
      String hex,
      String colourName,
      Map<Fiber, int> composition, {
      String? brand,
      required double left,
      required double top,
    }) => DetectedItem(
      scan: GarmentScanResult(
        type: Confident(type, confidence: 0.88, source: Provenance.aiInference),
        colors: Confident(
          ColorPalette([ItemColor.fromHex(hex, name: colourName)]),
          confidence: 0.84,
          source: Provenance.aiInference,
        ),
        composition: Confident(
          FabricComposition(composition),
          // Low on purpose: a garment lying twisted in a pile is a poor
          // subject, which is exactly why the wardrobe's record wins.
          confidence: 0.45,
          source: Provenance.aiInference,
        ),
        brand: brand == null
            ? null
            : Confident(brand, confidence: 0.6, source: Provenance.aiInference),
      ),
      boundingBox: BoundingBox(left: left, top: top, width: 0.3, height: 0.3),
      detectionConfidence: 0.9,
    );

    return PileScanResult(
      items: [
        seen(
          ItemType.hoodie,
          '#1F2A44',
          'Navy',
          const {Fiber.cotton: 78, Fiber.polyester: 20, Fiber.elastane: 2},
          brand: 'Nike',
          left: 0.05,
          top: 0.10,
        ),
        seen(
          ItemType.tShirt,
          '#F4F4F2',
          'White',
          const {Fiber.cotton: 100},
          brand: 'Everlane',
          left: 0.40,
          top: 0.08,
        ),
        seen(
          ItemType.jeans,
          '#2B3A55',
          'Indigo',
          const {Fiber.cotton: 98, Fiber.elastane: 2},
          left: 0.10,
          top: 0.52,
        ),
        seen(
          ItemType.sweater,
          '#3C3F44',
          'Charcoal',
          const {Fiber.wool: 100},
          left: 0.48,
          top: 0.48,
        ),
        seen(
          ItemType.dressShirt,
          '#B3322C',
          'Red',
          const {Fiber.linen: 100},
          left: 0.70,
          top: 0.20,
        ),
      ],
      // One garment visible and unidentifiable, so the screenshot shows the
      // honest "reshuffle and rescan" path rather than a tidy fiction.
      partiallyObscuredCount: 1,
    );
  }

  /// A photo of a person, read.
  ///
  /// Three garments, so the review shows every case it has words for: one
  /// the demo wardrobe already holds (shown, not ticked), one with a real
  /// outline, and one that is only a plain crop and says so. The pictures are
  /// the demo's prepared cutouts, which are real transparent PNGs.
  @override
  Future<WornScanResult> scanWorn(ScanImage image) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));

    lastDiagnostics = ScanDiagnostics(
      stagesRun: const ['gemini'],
      stageAnswered: 'gemini',
      elapsedMs: 2950,
    );

    final Map<String, Object?> pictures =
        jsonDecode(await rootBundle.loadString('assets/demo/cutouts.json'))
            as Map<String, Object?>;

    WornDetection worn(
      String picture,
      ItemType type,
      String hex,
      String colourName, {
      required String name,
      required CutoutKind kind,
      required double left,
      required double top,
    }) => WornDetection(
      scan: GarmentScanResult(
        type: Confident(type, confidence: 0.9, source: Provenance.aiInference),
        colors: Confident(
          ColorPalette([ItemColor.fromHex(hex, name: colourName)]),
          confidence: 0.84,
          source: Provenance.aiInference,
        ),
        suggestedName: name,
      ),
      boundingBox: BoundingBox(left: left, top: top, width: 0.4, height: 0.3),
      detectionConfidence: 0.9,
      cutout: base64Decode(pictures[picture]! as String),
      cutoutKind: kind,
    );

    return WornScanResult(
      detections: [
        worn(
          'demo-jumper',
          ItemType.sweater,
          '#3C3F44',
          'Charcoal',
          name: 'Charcoal jumper',
          kind: CutoutKind.outline,
          left: 0.30,
          top: 0.15,
        ),
        worn(
          'demo-hoodie',
          ItemType.hoodie,
          '#7A8F5C',
          'Sage',
          name: 'Sage hoodie',
          kind: CutoutKind.outline,
          left: 0.25,
          top: 0.40,
        ),
        worn(
          'demo-tee',
          ItemType.poloShirt,
          '#C8A24A',
          'Mustard',
          name: 'Mustard polo shirt',
          kind: CutoutKind.box,
          left: 0.30,
          top: 0.60,
        ),
      ],
    );
  }

  @override
  Future<Uint8List?> cutout(ScanImage image) async {
    // Returning null exercises the honest path: the item saves and the row
    // falls back to its colour swatch.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return null;
  }

  /// Never invokes ONNX Runtime Web or posts to a server in the demo.
  @override
  Future<({Uint8List? bytes, Duration? retryAfter})> cutoutAttempt(
    ScanImage image,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return (bytes: null, retryAfter: null);
  }

  @override
  Future<WasherProfile> identifyWasher({
    required String brand,
    required String model,
  }) async {
    throw const ScanFailure(
      'Exact model lookup is not available in the demo. Pick one of the preset '
      'brands above instead.',
      isRetryable: false,
    );
  }

  @override
  Future<DryerProfile> identifyDryer({
    required String brand,
    required String model,
  }) async {
    throw const ScanFailure(
      'Exact model lookup is not available in the demo. Pick one of the preset '
      'brands above instead.',
      isRetryable: false,
    );
  }

  @override
  Future<List<ObservedWear>> readCondition({
    required List<ScanImage> images,
    required String garment,
    String? fabric,
    String? known,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    return const [
      ObservedWear(
        type: WearType.pilling,
        severity: WearSeverity.slight,
        confidence: 0.82,
        note: 'Light pilling visible along the cuff (canned demo reading).',
      ),
    ];
  }

  @override
  Future<StyleAnswer> proposeOutfits({
    required List<WardrobeItem> wardrobe,
    required String occasion,
    String? season,
    int count = 4,
    String? note,
    bool suggestGaps = false,
    OccasionHistory occasions = const OccasionHistory.empty(),
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (wardrobe.isEmpty) {
      throw const ScanFailure(
        'There is nothing in your wardrobe to style yet.',
        isRetryable: false,
      );
    }

    final clean = [
      for (final item in wardrobe)
        if (item.lifecycle == LifecycleState.active) item,
    ];
    final pool = clean.isEmpty ? wardrobe : clean;
    final tops = pool.where((i) => i.category == ItemCategory.top).toList();
    final bottoms = pool
        .where((i) => i.category == ItemCategory.bottom)
        .toList();
    final shoes = pool
        .where((i) => i.category == ItemCategory.footwear)
        .toList();
    final outer = pool
        .where((i) => i.category == ItemCategory.outerwear)
        .toList();

    final outfits = <StyleProposal>[];
    if (tops.isNotEmpty && bottoms.isNotEmpty) {
      final firstTop = tops.first;
      final firstBottom = bottoms.first;
      outfits.add(
        StyleProposal(
          itemIds: [
            firstTop.id,
            firstBottom.id,
            if (shoes.isNotEmpty) shoes.first.id,
          ],
          rationale:
              'Demo Stylist idea: ${firstTop.displayName} paired with '
              '${firstBottom.displayName} keeps the silhouette balanced for '
              '${occasion.toLowerCase()} wear.',
        ),
      );
      if (outer.isNotEmpty) {
        final secondTop = tops.length > 1 ? tops[1] : firstTop;
        outfits.add(
          StyleProposal(
            itemIds: [
              secondTop.id,
              firstBottom.id,
              outer.first.id,
              if (shoes.isNotEmpty) shoes.first.id,
            ],
            rationale:
                'Demo Stylist idea: layering ${outer.first.displayName} over '
                '${secondTop.displayName} handles cool weather without '
                'competing colours.',
          ),
        );
      }
    }

    final pieces = <PieceProposal>[];
    if (suggestGaps && tops.isNotEmpty && bottoms.isNotEmpty) {
      pieces.add(
        PieceProposal(
          type: 'rain jacket',
          colors: const ['navy'],
          pairsWithIds: [tops.first.id, bottoms.first.id],
          rationale:
              'Demo gap idea: a breathable waterproof shell would cover wet '
              'days alongside your existing top and trousers.',
        ),
      );
    }

    return (outfits: outfits, pieces: pieces);
  }

  @override
  Future<String> askQuestion({
    required String question,
    required List<WardrobeItem> wardrobe,
    List<({bool fromUser, String text})> history = const [],
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 500));
    final trimmed = question.trim();
    if (trimmed.isEmpty) {
      throw const ScanFailure('Ask a question first.', isRetryable: false);
    }

    final lower = trimmed.toLowerCase();
    if (lower.contains('triangle')) {
      return 'Demo reply (no AI call made): the triangle symbol is bleaching. '
          'An empty triangle allows bleach, two diagonal stripes allow '
          'non-chlorine oxygen bleach only, and a crossed-out triangle forbids '
          'bleach altogether.';
    }
    if (lower.contains('jumper') ||
        lower.contains('wool') ||
        lower.contains('sweater') ||
        lower.contains('dryer')) {
      final jumper = wardrobe
          .where((i) => i.id.value == 'demo-jumper')
          .firstOrNull;
      final basis = jumper?.careLabel != null
          ? 'read off its care label'
          : 'inferred from its fabric (label not scanned yet)';
      return 'Demo reply (no AI call made): keep the Charcoal merino jumper '
          'out of the tumble dryer — wool felts with heat and agitation. Its '
          'care here is $basis. Dry flat away from direct heat.';
    }
    return 'Demo reply (no AI call made): Ask normally sends a summary of your '
        'wardrobe (${wardrobe.length} sample garments here) to your server so '
        'answers can distinguish scanned care labels from fabric guesses. Try '
        'asking about the triangle symbol or the wool jumper.';
  }

  @override
  Future<({bool reachable, String status, String? problem})> health() async => (
    reachable: true,
    status: 'ok',
    problem:
        'Demo mode: responses are canned inside your browser and no server is '
        'contacted.',
  );

  @override
  Future<CareTagScanResult> scanCareTag(List<ScanImage> images) async {
    await Future<void>.delayed(const Duration(milliseconds: 700));

    // A superwash label: it permits things the generic wool rule forbids, which
    // is the case the review screen exists to surface.
    return CareTagScanResult(
      instructions: const CareConstraint(
        method: WashMethod.machine,
        maxTempC: 40,
        agitation: Agitation.mild,
        tumbleDryAllowed: true,
        tumbleDryHeat: TumbleDryHeat.low,
        ironTemperature: IronTemperature.low,
      ),
      confidence: 0.91,
      composition: Confident(
        FabricComposition(const {Fiber.wool: 80, Fiber.nylon: 20}),
        confidence: 0.94,
        source: Provenance.tagScan,
      ),
      symbolsFound: const ['wash_40', 'tumble_low', 'iron_low', 'no_bleach'],
      unreadableSymbolCount: 1,
      // French, because the interesting half of reading a foreign label is
      // what the app says about having read one. The symbols are ISO 3758 and
      // identical everywhere, so the structured answer above is the same one
      // an English tag would give — which is exactly the point being made.
      language: 'fr',
      rawText:
          '80% LAINE 20% POLYAMIDE\n'
          'LAVER À 40°C — CYCLE DÉLICAT\n'
          'SÉCHAGE EN TAMBOUR À BASSE TEMPÉRATURE',
    );
  }

  /// A listing read from photographs.
  ///
  /// Built through the core's decoder from a literal map shaped like
  /// `contracts/examples/listing/describe.json`, so an answer the app could not
  /// read would fail here as it would against the real server. The demo cannot
  /// read that file at run time.
  @override
  Future<ListingFacts> describeListing(List<ScanImage> images) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));

    lastDiagnostics = ScanDiagnostics(
      stagesRun: const ['gemini'],
      stageAnswered: 'gemini',
      elapsedMs: 2140,
    );

    return listingFactsFromJson(_cannedDescription());
  }

  /// What a price search finds.
  ///
  /// Shaped like `contracts/examples/listing/prices_ok.json`, and decoded by
  /// the core as the real answer is. It always finds the same sweater's
  /// listings, which is what the demo's camera and its draft listing are both
  /// of.
  @override
  Future<PriceSearch> searchPrices(Map<String, Object?> request) async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));

    lastDiagnostics = ScanDiagnostics(
      stagesRun: const ['tavily', 'gemini'],
      stageAnswered: 'gemini',
      elapsedMs: 3920,
    );

    return priceSearchFromJson(
      _cannedPrices(
        searchedAt: DateTime.now().toUtc(),
        // Echoed back, as the real server does, so phrases the person
        // corrected come back as the ones that were tried.
        queries: request['queries'],
      ),
    );
  }
}

/// The demo's server, for tests of what it answers.
@visibleForTesting
AiGateway demoGateway() => _CannedGateway();

/// The demo wardrobe as the app opens on it, laundry piles included.
@visibleForTesting
List<WardrobeItem> demoWardrobe({DateTime? now}) =>
    _worn(_inPiles(_seed(now: now)), now: now);

/// Two garments with something to mend, so that Repairs has something to say.
List<WardrobeItem> _worn(List<WardrobeItem> items, {DateTime? now}) {
  const faults = {
    'Olive field jacket': (WearType.brokenFastener, WearSeverity.moderate),
    'Charcoal merino jumper': (WearType.pilling, WearSeverity.slight),
  };
  final at = now ?? DateTime.now();
  return [
    for (final item in items)
      if (faults[item.name] case (final type, final severity))
        item.copyWith(
          condition: ConditionAssessment([
            WearObservation(type: type, severity: severity, observedAt: at),
          ]),
        )
      else
        item,
  ];
}

/// A small wardrobe covering the cases the UI has to handle.
///
/// Chosen so the demo shows real behaviour rather than a uniform list:
/// something with a scanned label and something without, a garment that needs
/// its label read, a favourite, a never-worn item and a bleeding red.
///
/// All dates are relative to [now] (defaulting to today) so the demo never
/// goes stale.
List<WardrobeItem> _seed({DateTime? now}) {
  final today = now ?? DateTime.now();
  final anchor = DateTime(today.year, today.month, today.day, 9);

  WardrobeItem build({
    required String id,
    required String name,
    required ItemType type,
    required Map<Fiber, int> composition,
    required String hex,
    required String colorName,
    String? brand,
    String? size,
    double typeConfidence = 0.94,
    double compositionConfidence = 0.9,
    Provenance compositionSource = Provenance.tagScan,
    CareProfile? care,
    Confident<CareConstraint>? careLabel,
    UsageStats usage = const UsageStats.none(),
    bool isFavorite = false,
    int addedDaysAgo = 0,
    PurchaseInfo? purchase,
  }) {
    final item = WardrobeItem(
      id: ItemId(id),
      name: name,
      type: Confident(
        type,
        confidence: typeConfidence,
        source: Provenance.aiInference,
      ),
      composition: Confident(
        FabricComposition(composition),
        confidence: compositionConfidence,
        source: compositionSource,
      ),
      colors: Confident(
        ColorPalette([ItemColor.fromHex(hex, name: colorName)]),
        confidence: 0.91,
        source: Provenance.aiInference,
      ),
      brand: brand == null ? null : Confident.fromUser(brand),
      sizeLabel: size,
      careLabel: careLabel,
      care: const CareProfile.unknown(),
      usage: usage,
      isFavorite: isFavorite,
      purchase: purchase,
      addedAt: anchor.subtract(Duration(days: addedDaysAgo)),
      updatedAt: anchor,
    );

    // Care is resolved the same way the scan flow resolves it, so the demo
    // shows what the rule table actually concludes rather than hand-written
    // instructions that could quietly disagree with it.
    return item.copyWith(
      care: care ?? const CareResolver().forItem(item).profile,
    );
  }

  return [
    build(
      id: 'demo-jumper',
      name: 'Charcoal merino jumper',
      type: ItemType.sweater,
      composition: const {Fiber.wool: 100},
      hex: '#3C3F44',
      colorName: 'Charcoal',
      brand: 'Uniqlo',
      // Read from a photo, not a label — so this one asks to be scanned.
      compositionSource: Provenance.aiInference,
      compositionConfidence: 0.61,
      usage: UsageStats(
        timesWorn: 12,
        timesWashed: 4,
        lastWornAt: anchor.subtract(const Duration(days: 130)),
      ),
      addedDaysAgo: 40,
      purchase: PurchaseInfo(
        priceMinorUnits: 5990,
        currencyCode: 'EUR',
        purchasedAt: anchor.subtract(const Duration(days: 400)),
      ),
    ),
    build(
      id: 'demo-tee',
      name: 'White cotton tee',
      type: ItemType.tShirt,
      composition: const {Fiber.cotton: 100},
      hex: '#F4F4F2',
      colorName: 'White',
      brand: 'Everlane',
      // Its label has been read, so this one is advice from the manufacturer
      // rather than from a rule — and the app stops asking to scan it.
      careLabel: Confident(
        const CareConstraint(
          method: WashMethod.machine,
          maxTempC: 40,
          agitation: Agitation.normal,
          tumbleDryAllowed: true,
          tumbleDryHeat: TumbleDryHeat.medium,
        ),
        confidence: 0.95,
        source: Provenance.tagScan,
      ),
      usage: UsageStats(
        timesWorn: 31,
        timesWashed: 22,
        lastWornAt: anchor.subtract(const Duration(days: 3)),
      ),
      addedDaysAgo: 120,
    ),
    build(
      id: 'demo-hoodie',
      name: 'Navy Nike hoodie',
      type: ItemType.hoodie,
      composition: const {
        Fiber.cotton: 78,
        Fiber.polyester: 20,
        Fiber.elastane: 2,
      },
      hex: '#1F2A44',
      colorName: 'Navy',
      brand: 'Nike',
      isFavorite: true,
      usage: UsageStats(
        timesWorn: 24,
        timesWashed: 9,
        lastWornAt: anchor.subtract(const Duration(days: 6)),
      ),
      addedDaysAgo: 15,
    ),
    build(
      id: 'demo-jeans',
      name: 'Selvedge jeans',
      type: ItemType.jeans,
      composition: const {Fiber.cotton: 98, Fiber.elastane: 2},
      hex: '#2B3A55',
      colorName: 'Indigo',
      brand: "Levi's",
      usage: UsageStats(
        timesWorn: 46,
        timesWashed: 6,
        lastWornAt: anchor.subtract(const Duration(days: 4)),
      ),
      addedDaysAgo: 200,
    ),
    build(
      id: 'demo-silk',
      name: 'Cream silk blouse',
      type: ItemType.blouse,
      composition: const {Fiber.silk: 100},
      hex: '#EFE3CE',
      colorName: 'Cream',
      addedDaysAgo: 8,
      purchase: PurchaseInfo(
        priceMinorUnits: 12000,
        currencyCode: 'EUR',
        purchasedAt: anchor.subtract(const Duration(days: 8)),
      ),
    ),
    build(
      id: 'demo-red',
      name: 'Red linen shirt',
      type: ItemType.dressShirt,
      composition: const {Fiber.linen: 100},
      hex: '#B3322C',
      colorName: 'Red',
      brand: 'Uniqlo',
      // New and saturated, so the app isolates it from a shared load.
      usage: UsageStats(
        timesWorn: 1,
        timesWashed: 0,
        lastWornAt: anchor.subtract(const Duration(days: 1)),
      ),
      addedDaysAgo: 2,
    ),
    build(
      id: 'demo-towel',
      name: 'Bath towel',
      type: ItemType.bathTowel,
      composition: const {Fiber.cotton: 100},
      hex: '#8FB3C7',
      colorName: 'Pale blue',
      usage: const UsageStats(timesWorn: 0, timesWashed: 3),
      addedDaysAgo: 60,
    ),
    build(
      id: 'demo-chinos',
      name: 'Stone chinos',
      type: ItemType.chinos,
      composition: const {Fiber.cotton: 97, Fiber.elastane: 3},
      hex: '#C9BFA8',
      colorName: 'Stone',
      brand: 'Uniqlo',
      usage: UsageStats(
        timesWorn: 18,
        timesWashed: 7,
        lastWornAt: anchor.subtract(const Duration(days: 11)),
      ),
      addedDaysAgo: 300,
    ),
    build(
      id: 'demo-trousers',
      name: 'Black tailored trousers',
      type: ItemType.trousers,
      composition: const {Fiber.wool: 55, Fiber.polyester: 45},
      hex: '#1E1E22',
      colorName: 'Black',
      brand: 'COS',
      // Clean and in the wardrobe, which is the point of them: every other
      // bottom is in the wash, and with none clean the Outfits screen had
      // nothing to put together and showed its empty state instead of an
      // outfit.
      usage: UsageStats(
        timesWorn: 5,
        timesWashed: 1,
        lastWornAt: anchor.subtract(const Duration(days: 9)),
      ),
      addedDaysAgo: 90,
    ),
    build(
      id: 'demo-jacket',
      name: 'Olive field jacket',
      type: ItemType.jacket,
      composition: const {Fiber.cotton: 100},
      hex: '#6B7A3A',
      colorName: 'Olive',
      usage: UsageStats(
        timesWorn: 9,
        timesWashed: 1,
        lastWornAt: anchor.subtract(const Duration(days: 20)),
      ),
      addedDaysAgo: 500,
    ),
    build(
      id: 'demo-sneakers',
      name: 'White trainers',
      type: ItemType.sneakers,
      composition: const {Fiber.cotton: 60, Fiber.polyester: 40},
      hex: '#EDEDE8',
      colorName: 'White',
      usage: UsageStats(
        timesWorn: 60,
        timesWashed: 1,
        lastWornAt: anchor.subtract(const Duration(days: 2)),
      ),
      addedDaysAgo: 420,
    ),
    // Two garments that have gone more than a year unworn, so Insights and the
    // Sell tab have something to offer, dated relative to today.
    build(
      id: 'demo-cardigan',
      name: 'Mustard cardigan',
      type: ItemType.cardigan,
      composition: const {Fiber.wool: 70, Fiber.acrylic: 30},
      hex: '#C79A2B',
      colorName: 'Mustard',
      brand: 'Zara',
      usage: UsageStats(
        timesWorn: 3,
        timesWashed: 1,
        lastWornAt: anchor.subtract(const Duration(days: 520)),
      ),
      addedDaysAgo: 900,
    ),
    build(
      id: 'demo-boots',
      name: 'Brown chelsea boots',
      type: ItemType.boots,
      composition: const {Fiber.cotton: 100},
      hex: '#5B3A26',
      colorName: 'Brown',
      // Never worn, and added long enough ago to count.
      addedDaysAgo: 600,
    ),
    // Six of each, with the brand and size that let the wardrobe see they are
    // copies and show them as one tile. Without those it lists all twelve.
    for (var i = 0; i < 6; i++)
      build(
        id: 'demo-socks-$i',
        name: 'Black socks',
        type: ItemType.socks,
        composition: const {
          Fiber.cotton: 80,
          Fiber.polyester: 18,
          Fiber.elastane: 2,
        },
        hex: '#1B1B1F',
        colorName: 'Black',
        brand: 'Uniqlo',
        size: '9-11',
        usage: UsageStats(
          timesWorn: 30 + i,
          timesWashed: 28 + i,
          lastWornAt: anchor.subtract(Duration(days: i + 1)),
        ),
        addedDaysAgo: 260,
      ),
    for (var i = 0; i < 6; i++)
      build(
        id: 'demo-pants-$i',
        name: 'Gray shorts',
        type: ItemType.underwear,
        composition: const {Fiber.cotton: 95, Fiber.elastane: 5},
        hex: '#5A5A60',
        colorName: 'Gray',
        brand: 'Uniqlo',
        size: 'M',
        usage: UsageStats(
          timesWorn: 34 + i,
          timesWashed: 33 + i,
          lastWornAt: anchor.subtract(Duration(days: i + 1)),
        ),
        addedDaysAgo: 260,
      ),
    build(
      id: 'demo-pajamas',
      name: 'Striped pajamas',
      type: ItemType.pajamas,
      composition: const {Fiber.cotton: 100},
      hex: '#8C9BB5',
      colorName: 'Faded blue',
      usage: UsageStats(
        timesWorn: 90,
        timesWashed: 40,
        lastWornAt: anchor.subtract(const Duration(days: 1)),
      ),
      addedDaysAgo: 700,
    ),
  ];
}

/// About two months of what was worn, for the calendar.
///
/// Dated back from [now], because the calendar opens on the current month and
/// a history that stopped in August would show an empty grid in November. A
/// rotation of five outfits, with gaps — some days nobody logged anything, as
/// in life — and one of the five is four pieces so the grid shows its "+1".
@visibleForTesting
List<WardrobeEvent> demoWearHistory({DateTime? now}) {
  final today = now ?? DateTime.now();
  const outfits = [
    ['demo-tee', 'demo-jeans', 'demo-sneakers'],
    ['demo-hoodie', 'demo-chinos', 'demo-sneakers'],
    ['demo-jumper', 'demo-trousers'],
    ['demo-silk', 'demo-trousers', 'demo-sneakers'],
    ['demo-red', 'demo-chinos', 'demo-jacket', 'demo-sneakers'],
  ];

  final events = <WardrobeEvent>[];
  for (var back = 1; back <= 61; back++) {
    // Gaps: a day in seven, and the odd extra one.
    if (back % 7 == 3 || back % 11 == 0) continue;
    final at = DateTime(today.year, today.month, today.day - back, 8, 30);
    for (final id in outfits[(back * 3) % outfits.length]) {
      events.add(
        ItemWorn(
          id: EventId('demo-wear-$back-$id'),
          itemId: ItemId(id),
          occurredAt: at,
        ),
      );
    }
  }
  return events;
}

/// Spreads a few garments across the laundry piles.
///
/// Left as one clean wardrobe, every laundry tab but the first was empty — so
/// the screen that exists to show four piles and a plan demonstrated an empty
/// state four times. This is a mid-week wardrobe rather than a freshly folded
/// one, which is the state anybody actually opens the app in.
List<WardrobeItem> _inPiles(List<WardrobeItem> items) {
  const staged = {
    'demo-tee': LifecycleState.inLaundry,
    'demo-jeans': LifecycleState.inLaundry,
    'demo-red': LifecycleState.inLaundry,
    'demo-socks-0': LifecycleState.inLaundry,
    'demo-hoodie': LifecycleState.beingWashed,
    'demo-chinos': LifecycleState.beingWashed,
    'demo-towel': LifecycleState.beingDried,
  };

  return [
    for (final item in items)
      if (staged[item.id.value] case final LifecycleState stage)
        item.copyWith(lifecycle: stage)
      else
        item,
  ];
}

/// A couple of outfits someone would plausibly have kept.
List<Outfit> _demoOutfits({DateTime? now}) {
  final at = now ?? DateTime.now();
  return [
    Outfit(
      id: const OutfitId('demo-outfit-weekend'),
      name: 'Weekend',
      itemIds: const [
        ItemId('demo-hoodie'),
        ItemId('demo-jeans'),
        ItemId('demo-sneakers'),
      ],
      usage: UsageStats(
        timesWorn: 9,
        lastWornAt: at.subtract(const Duration(days: 4)),
      ),
      createdAt: at.subtract(const Duration(days: 90)),
      updatedAt: at.subtract(const Duration(days: 4)),
    ),
    Outfit(
      id: const OutfitId('demo-outfit-office'),
      name: 'Monday office',
      occasion: Occasion.work,
      itemIds: const [
        ItemId('demo-tee'),
        ItemId('demo-chinos'),
        ItemId('demo-jacket'),
      ],
      usage: UsageStats(
        timesWorn: 3,
        lastWornAt: at.subtract(const Duration(days: 11)),
      ),
      createdAt: at.subtract(const Duration(days: 40)),
      updatedAt: at.subtract(const Duration(days: 11)),
    ),
  ];
}

/// The Sell tab's three listings, one in each state.
///
/// Chosen so the tab, and the editor behind each, show real behaviour and not
/// a uniform list: a draft with the evidence for its price attached, a listing
/// that has sat long enough to be nudged, and a sale.
///
/// Dated from [now], because the nudge is measured against the clock and a
/// listing "posted on the 3rd" stops being sixteen days old the day after.
/// Their photographs are drawn from the demo garments' pictures, because the
/// demo has no camera roll; a real listing holds photographs taken for it.
@visibleForTesting
List<Listing> demoListings(List<WardrobeItem> wardrobe, {DateTime? now}) {
  final at = now ?? DateTime.now().toUtc();

  /// The garment's photograph, or nothing when the garment has none.
  List<ListingPhoto> photoOf(String id, ListingShot shot) => [
    for (final item in wardrobe)
      if (item.id.value == id)
        for (final photo in item.photos.photos.take(1))
          ListingPhoto(uri: photo.uri, shot: shot),
  ];

  return [
    // A draft written from photographs of the jumper, with a price search
    // that found sales: the editor has comparables, what it costs new, a
    // suggestion and what is left after Depop's share to show.
    Listing.fromFacts(
      id: const ListingId('demo-listing-1'),
      now: at.subtract(const Duration(hours: 3)),
      facts: listingFactsFromJson(_cannedDescription()),
      photos: photoOf('demo-jumper', ListingShot.cover),
    ).copyWith(
      department: DepopDepartment.men,
      condition: DepopCondition.usedExcellent,
      // The suggestion's own figure, which the person has agreed to.
      priceCents: 3000,
      priceSearch: priceSearchFromJson(
        _cannedPrices(searchedAt: at.subtract(const Duration(hours: 2))),
      ),
      updatedAt: at.subtract(const Duration(hours: 2)),
    ),

    // Up for sale for sixteen days: two days past the point a listing is worth
    // refreshing.
    Listing(
      id: const ListingId('demo-listing-2'),
      createdAt: at.subtract(const Duration(days: 17)),
      updatedAt: at.subtract(const Duration(days: 16)),
      status: ListingStatus.listed,
      listedAt: at.subtract(const Duration(days: 16)),
      department: DepopDepartment.men,
      title: "Levi's 501 straight leg jeans medium wash W32 L32",
      itemType: ItemType.jeans,
      brand: "Levi's",
      sizeLabel: 'W32 L32',
      condition: DepopCondition.usedGood,
      colours: const [DepopColour.blue],
      material: '100% cotton',
      measurements: const Measurements(waistIn: 32, inseamIn: 32),
      flaws: const ['light fading at the knees'],
      styleWords: const ['straight leg', 'denim', 'classic'],
      priceCents: 4500,
      photos: photoOf('demo-jeans', ListingShot.cover),
    ),

    // Sold for less than it was asked at, as a buyer's offer usually leaves it.
    Listing(
      id: const ListingId('demo-listing-3'),
      createdAt: at.subtract(const Duration(days: 40)),
      updatedAt: at.subtract(const Duration(days: 22)),
      status: ListingStatus.sold,
      listedAt: at.subtract(const Duration(days: 38)),
      soldAt: at.subtract(const Duration(days: 22)),
      soldPriceCents: 3400,
      department: DepopDepartment.women,
      title: "Vintage cream silk button up blouse women's medium",
      itemType: ItemType.blouse,
      sizeLabel: 'M',
      condition: DepopCondition.likeNew,
      colours: const [DepopColour.cream],
      material: '100% silk',
      styleWords: const ['vintage', 'silk', 'button up'],
      priceCents: 3800,
      photos: photoOf('demo-silk', ListingShot.cover),
    ),
  ];
}

/// What the demo reads off photographs.
///
/// With nothing known, the garment its camera always shows: the charcoal
/// jumper. Only what a photograph of a jumper's front can show — no size and
/// no fabric, since no label is in it, which is how the real server treats a
/// photograph with no label. Shaped like `describe.json`.
Map<String, Object?> _cannedDescription() => {
  'title': 'Uniqlo merino wool crewneck sweater charcoal',
  'itemType': 'sweater',
  'brand': {'value': 'Uniqlo', 'confidence': 0.71, 'source': 'aiInference'},
  'colors': ['Charcoal'],
  'styleWords': ['merino', 'crewneck', 'minimal'],
  'visibleFlaws': ['light pilling on the sleeves'],
  'searchQueries': {
    'depop': 'Uniqlo merino wool crewneck sweater charcoal',
    'retail': 'Uniqlo extra fine merino crew neck sweater charcoal',
  },
};

/// A price search that found the jumper's listings, shaped like
/// `prices_ok.json`.
///
/// Two sales of the same sweater at $24 and $26, one more asking $30 and a
/// similar one at $34, so the suggestion has the whole rule to show: the middle
/// of the sales, $25, asked 12% higher for offers, is $28, which lists at $30
/// and leaves $28.56 after Depop's fees. What it costs new is another brand's
/// crewneck at $60, which is only a similar item, so it caps nothing.
///
/// Every link is an address on depop.com or nike.com, in the form of the
/// contract's examples. They are examples and not listings, so one that is
/// followed may find nothing there, which is harmless.
Map<String, Object?> _cannedPrices({
  required DateTime searchedAt,
  Object? queries,
}) => {
  'status': 'ok',
  'searchedAt': searchedAt.toIso8601String(),
  'provider': 'tavily',
  'queries':
      queries ??
      {
        'depop': 'Uniqlo merino wool crewneck sweater charcoal',
        'retail': 'Uniqlo extra fine merino crew neck sweater charcoal',
      },
  'comparables': [
    {
      'title': 'Uniqlo extra fine merino crewneck sweater charcoal M',
      'url': 'https://www.depop.com/products/example-uniqlo-merino-charcoal/',
      'price': 26.0,
      'currency': 'USD',
      'sold': true,
      'condition': 'Used - Excellent',
      'match': 'same',
      'why': 'Same Uniqlo merino crewneck, also charcoal',
    },
    {
      'title': 'Uniqlo merino wool crew neck sweater dark grey',
      'url': 'https://www.depop.com/products/example-uniqlo-merino-dark-grey/',
      'price': 24.0,
      'currency': 'USD',
      'sold': true,
      'condition': 'Used - Good',
      'match': 'same',
      'why': 'Same Uniqlo merino crewneck in a dark grey',
    },
    {
      'title': 'Uniqlo merino crewneck sweater grey size S',
      'url': 'https://www.depop.com/products/example-uniqlo-merino-grey-s/',
      'price': 30.0,
      'currency': 'USD',
      'sold': false,
      'match': 'same',
      'why': 'Same Uniqlo merino crewneck, listed and not sold',
    },
    {
      'title': 'J.Crew merino wool crewneck sweater heather charcoal',
      'url': 'https://www.depop.com/products/example-jcrew-merino-charcoal/',
      'price': 34.0,
      'currency': 'USD',
      'match': 'similar',
      'why': 'Comparable merino crewneck from a similar brand',
    },
  ],
  'retail': [
    {
      'title': 'Nike Sportswear Club Fleece Crew',
      'url': 'https://www.nike.com/t/sportswear-club-fleece-crew-example',
      'price': 60.0,
      'currency': 'USD',
      'seller': 'nike.com',
      'match': 'similar',
    },
  ],
  'excluded': {'notUsd': 2, 'unverifiedPrice': 1, 'notComparable': 4},
};
