/// The wash timer: when it is ready, being told, and letting go.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/data/notifications/nudges.dart';
import 'package:washing_advice/features/laundry/dry_by_card.dart';
import 'package:washing_advice/features/laundry/evening_nudge.dart';
import 'package:washing_advice/features/laundry/laundry_controller.dart';
import 'package:washing_advice/features/laundry/wash_timers.dart';
import 'package:washing_advice/main.dart';

import '../support/fixtures.dart';
import '../support/recording_nudges.dart';

void main() {
  late InMemoryWardrobeRepository wardrobe;
  late SettingsStore settings;
  late DateTime now;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(await SharedPreferences.getInstance());
    wardrobe = InMemoryWardrobeRepository();
    now = DateTime(2026, 12, 23, 17, 10);
    await wardrobe.save(
      confidentItem(
        id: 'tee',
        name: 'White tee',
        lifecycle: LifecycleState.inLaundry,
      ),
    );
  });

  ProviderContainer start({Nudges nudges = const NoNudges()}) {
    final container = ProviderContainer(
      overrides: [
        settingsStoreProvider.overrideWithValue(settings),
        savedWashTimersProvider.overrideWithValue(settings.washTimers),
        wardrobeRepositoryProvider.overrideWithValue(wardrobe),
        outfitRepositoryProvider.overrideWithValue(InMemoryOutfitRepository()),
        eventLogProvider.overrideWithValue(InMemoryEventLog()),
        imageStoreProvider.overrideWithValue(MemoryImageStore()),
        nudgesProvider.overrideWithValue(nudges),
        dryByClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<void> open(WidgetTester tester, ProviderContainer app) async {
    tester.view.physicalSize = const Size(400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: const WashingAdviceApp(initialLocation: '/laundry'),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> startLoad(WidgetTester tester) async {
    await tester.ensureVisible(find.text('Start this load'));
    await tester.tap(find.text('Start this load'));
    await tester.pumpAndSettle();
  }

  testWidgets('starting a load says when it is ready, and later that it is', (
    tester,
  ) async {
    final app = start();
    await open(tester, app);
    await startLoad(tester);

    expect(
      find.text('1 garment in the wash. Ready about 6:10 PM.'),
      findsOneWidget,
    );
    expect(settings.washTimers.single.itemIds, const [ItemId('tee')]);

    await tester.tap(find.textContaining('Washing'));
    await tester.pumpAndSettle();
    expect(find.text('Ready about 6:10 PM'), findsOneWidget);
    expect(find.textContaining('60 min left'), findsOneWidget);
    // The web app must not promise what it cannot do.
    expect(find.textContaining('cannot remind you'), findsOneWidget);

    await tester.tap(find.byTooltip('5 minutes less'));
    await tester.pumpAndSettle();
    expect(find.text('Ready about 6:05 PM'), findsOneWidget);

    now = now.add(const Duration(minutes: 55));
    await tester.pump(const Duration(minutes: 55));
    await tester.pumpAndSettle();
    expect(find.textContaining('The wash is done.'), findsOneWidget);
    expect(find.text('Done. Hang it up now'), findsOneWidget);
  });

  testWidgets('Undo takes the timer back too', (tester) async {
    final app = start();
    await open(tester, app);
    await startLoad(tester);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();

    expect(app.read(washTimersProvider), isEmpty);
    expect(settings.washTimers, isEmpty);
  });

  testWidgets('moving the clothes on ends it', (tester) async {
    final nudges = RecordingNudges();
    final app = start(nudges: nudges);
    await open(tester, app);
    await startLoad(tester);
    expect(nudges.once, hasLength(1));

    await app.read(laundryControllerProvider).move([
      const ItemId('tee'),
    ], LifecycleState.beingDried);
    await tester.pumpAndSettle();

    expect(app.read(washTimersProvider), isEmpty);
    expect(nudges.once, isEmpty);
  });

  LaundryLoad load(ProviderContainer app, WardrobeItem item) =>
      app.read(laundrySorterProvider).sort([item]).loads.single;

  test('a phone is told once, at the time it is done', () async {
    final nudges = RecordingNudges();
    final app = start(nudges: nudges);
    final timers = app.read(washTimersProvider.notifier);
    final timer = timers.timerFor(
      load(app, (await wardrobe.query(const WardrobeQuery())).single),
    );
    await timers.add(timer);
    expect(nudges.permissionRequests, 1);
    expect(nudges.once.values.single.at, timer.doneAt);

    await timers.adjust(timer.id, const Duration(minutes: 20));
    expect(
      nudges.once.values.single.at,
      timer.doneAt.add(const Duration(minutes: 20)),
    );
    expect(await timers.setReminding(false), isTrue);
    expect(nudges.once, isEmpty);
  });

  test('a no is remembered, and the timer still runs', () async {
    final nudges = RecordingNudges(grant: false);
    final app = start(nudges: nudges);
    final timers = app.read(washTimersProvider.notifier);
    await timers.add(
      timers.timerFor(
        load(app, (await wardrobe.query(const WardrobeQuery())).single),
      ),
    );
    expect(nudges.once, isEmpty);
    expect(settings.washReminder, isFalse);
    expect(app.read(washTimersProvider), hasLength(1));
  });

  test('a running wash survives the app being closed', () async {
    final app = start();
    final timers = app.read(washTimersProvider.notifier);
    await timers.add(
      timers.timerFor(
        load(app, (await wardrobe.query(const WardrobeQuery())).single),
      ),
    );
    expect(start().read(washTimersProvider), hasLength(1));
  });
}
