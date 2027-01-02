/// Linking a device, from both ends, and the settings around it.
///
/// Driven through the real app and router, because half of what matters is in
/// between: a link opens the right screen, the code does not stay in the
/// address, and a code from a stranger changes nothing.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/laundry/evening_nudge.dart';
import 'package:washing_advice/features/sync/link_screen.dart';
import 'package:washing_advice/features/sync/pairing.dart';
import 'package:washing_advice/features/sync/pairing_code.dart';
import 'package:washing_advice/features/sync/photo_transfer.dart';
import 'package:washing_advice/features/sync/qr_view.dart';
import 'package:washing_advice/features/sync/scan_camera.dart';
import 'package:washing_advice/features/sync/sync_controller.dart';
import 'package:washing_advice/main.dart';

import '../support/fake_sync.dart';
import '../support/fixtures.dart';
import '../support/recording_nudges.dart';

final _theirs = PairingCode(
  server: Uri.parse('https://wash.example.com/'),
  token: 'x1' * 24,
);
final _mine = 'm2' * 24;

void main() {
  late ProviderContainer container;
  late SettingsStore settings;
  late FakeSync sync;
  late List<Uri> checked;
  var reachable = true;
  String? clipboard;

  setUp(() {
    checked = [];
    reachable = true;
    clipboard = null;
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          switch (call.method) {
            case 'Clipboard.setData':
              clipboard = (call.arguments as Map)['text'] as String?;
            case 'Clipboard.getData':
              return {'text': clipboard};
          }
          return null;
        });
  });

  Future<void> open(
    WidgetTester tester, {
    String at = linkRoute,
    Map<String, Object> stored = const {},
    List<WardrobeItem> wardrobe = const [],
    bool live = true,
    bool browserTab = false,
    ScanCamera? camera,
    String? page,
    Size size = const Size(400, 1600),
    double text = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    SharedPreferences.setMockInitialValues(stored);
    settings = SettingsStore(await SharedPreferences.getInstance());
    container = ProviderContainer(
      overrides: [
        liveAppProvider.overrideWithValue(live),
        settingsStoreProvider.overrideWithValue(settings),
        wardrobeRepositoryProvider.overrideWithValue(
          InMemoryWardrobeRepository(wardrobe),
        ),
        outfitRepositoryProvider.overrideWithValue(InMemoryOutfitRepository()),
        eventLogProvider.overrideWithValue(InMemoryEventLog()),
        imageStoreProvider.overrideWithValue(MemoryImageStore()),
        nudgesProvider.overrideWithValue(RecordingNudges()),
        phoneBrowserTabProvider.overrideWithValue(browserTab),
        scanCameraProvider.overrideWithValue(camera),
        pageAddressProvider.overrideWithValue(
          page == null ? null : Uri.parse(page),
        ),
        syncControllerProvider.overrideWith((ref) => sync = FakeSync(ref)),
        serverCheckProvider.overrideWithValue((server) async {
          checked.add(server);
          return (
            reachable: reachable,
            status: reachable ? 'ok' : 'unreachable',
            problem: null,
          );
        }),
      ],
    );
    addTearDown(container.dispose);
    container.read(syncControllerProvider);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: WashingAdviceApp(initialLocation: at),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  String address(WidgetTester tester) => GoRouter.of(
    tester.element(find.byType(Scaffold).last),
  ).routeInformationProvider.value.uri.toString();

  final linkButton = find.widgetWithText(FilledButton, 'Link this device');
  final tick = find.byType(CheckboxListTile);

  const linkedTo = 'https://mine.example.com';
  Map<String, Object> linked() => {'syncToken': _mine, 'backendUrl': linkedTo};

  group('using a code', () {
    testWidgets('a link names the server and waits to be told', (tester) async {
      await open(tester, at: '$linkRoute/${_theirs.encode()}');

      expect(find.text('https://wash.example.com'), findsOneWidget);
      expect(address(tester), linkRoute);
      expect(tester.widget<FilledButton>(linkButton).onPressed, isNull);
      expect(settings.syncToken, isNull);
      expect(settings.hasSavedBackendUrl, isFalse);
      expect(checked, isEmpty);
    });

    testWidgets('the key is never told to the browser, or printed', (
      tester,
    ) async {
      final told = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.navigation,
        (call) async {
          told.add('${call.arguments}');
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.navigation,
          null,
        ),
      );
      final print = debugPrint;
      debugPrint = (message, {wrapWidth}) => told.add('$message');
      try {
        await open(tester, at: '$linkRoute/${_theirs.encode()}');
        await tap(tester, tick);
        await tap(tester, linkButton);
      } finally {
        debugPrint = print;
      }
      expect(settings.syncToken, _theirs.token);
      expect(told, isNotEmpty);
      for (final text in told) {
        expect(text, isNot(contains('WA1-')));
        expect(text, isNot(contains(_theirs.token)));
      }
    });

    testWidgets('typing the address and the key does the same', (tester) async {
      await open(tester);
      await tap(tester, find.text('Type it by hand instead'));
      final server = find.widgetWithText(TextField, 'Server address').first;
      final key = find.widgetWithText(TextField, 'Key');

      await tester.enterText(server, 'wash.example.com');
      await tester.enterText(key, _theirs.typedKey.replaceFirst('x', 'y'));
      await tap(tester, find.text('Use this key'));
      expect(find.textContaining('letter wrong'), findsOneWidget);

      await tester.enterText(key, _theirs.typedKey);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Link this device?'), findsOneWidget);
      expect(settings.syncToken, isNull);
      await tap(tester, tick);
      await tap(tester, linkButton);
      expect(settings.syncToken, _theirs.token);
    });

    testWidgets('Enter sends a code that was typed in', (tester) async {
      await open(tester);
      final field = find.widgetWithText(
        TextField,
        'Code from the other device',
      );
      expect(
        tester.widget<TextField>(field).keyboardType,
        isNot(TextInputType.multiline),
      );
      await tester.enterText(field, _theirs.encode());
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Link this device?'), findsOneWidget);
    });

    testWidgets('an empty clipboard is said', (tester) async {
      clipboard = '';
      await open(tester);
      await tap(tester, find.text('Paste the code'));
      expect(find.textContaining('nothing to paste'), findsOneWidget);
    });

    testWidgets('an http server is explained on an https page', (tester) async {
      final home = PairingCode(
        server: Uri.parse('http://192.168.1.20:8000'),
        token: _theirs.token,
      );
      await open(
        tester,
        at: '$linkRoute/${home.encode()}',
        page: 'https://me.github.io/App/',
      );
      expect(find.textContaining('Tailscale Serve'), findsOneWidget);
      expect(linkButton, findsNothing);
      await tap(tester, find.text('Go back'));
      expect(settings.syncToken, isNull);

      // The same code is fine for an app that is not a web page.
      await tester.pumpWidget(const SizedBox());
      await open(tester, at: '$linkRoute/${home.encode()}');
      expect(linkButton, findsOneWidget);
    });

    testWidgets('moving server waits for the sync in hand', (tester) async {
      final moved = PairingCode(server: _theirs.server, token: _mine);
      await open(tester, stored: linked());
      sync.takes = const Duration(seconds: 20);
      unawaited(sync.run());
      final done = container.read(pairingProvider).apply(moved);
      await tester.pump(const Duration(seconds: 10));
      expect(settings.backendUrl, linkedTo);
      await tester.pump(const Duration(seconds: 11));
      expect(await done, isTrue);
      expect(settings.backendUrl, '${_theirs.server}');
      // What the finished run wrote down was about the old server.
      expect(settings.pushedAt, isNull);
    });

    testWidgets('said yes to, it links and syncs', (tester) async {
      await open(tester, at: '$linkRoute/${_theirs.encode()}');
      await tap(tester, tick);
      await tap(tester, linkButton);

      expect(checked, [_theirs.server]);
      expect(settings.syncToken, _theirs.token);
      expect(container.read(backendUrlProvider), '${_theirs.server}');
      expect(sync.runs, 1);
      expect(settings.welcomed, isTrue);
      expect(find.text('This device is linked'), findsOneWidget);
    });

    testWidgets('pasting does the same as scanning', (tester) async {
      clipboard = '${_theirs.encode()}\n';
      await open(tester);
      await tap(tester, find.text('Paste the code'));
      expect(find.text('https://wash.example.com'), findsOneWidget);
      await tap(tester, tick);
      await tap(tester, linkButton);
      expect(settings.syncToken, _theirs.token);
    });

    group('with the camera', () {
      late ValueChanged<String> sees;
      late ValueChanged<String> fails;
      final picture = find.byKey(const Key('picture'));
      Widget camera({
        required ValueChanged<String> onText,
        required ValueChanged<String> onProblem,
      }) {
        sees = onText;
        fails = onProblem;
        return const SizedBox.expand(key: Key('picture'));
      }

      testWidgets('the camera waits to be asked', (tester) async {
        await open(tester, camera: camera);
        expect(picture, findsNothing);
        await tap(tester, find.text('Scan the code'));
        expect(picture, findsOneWidget);
        await tap(tester, find.text('Stop scanning'));
        expect(picture, findsNothing);
      });

      testWidgets('a scanned code still waits to be agreed to', (tester) async {
        await open(tester, camera: camera);
        await tap(tester, find.text('Scan the code'));
        final link = _theirs.linkFor(Uri.parse('https://app.example.com/'));
        sees(link);
        sees(link);
        await tester.pumpAndSettle();

        expect(picture, findsNothing);
        expect(find.text('https://wash.example.com'), findsOneWidget);
        expect(settings.syncToken, isNull);

        await tap(tester, tick);
        await tap(tester, linkButton);
        expect(settings.syncToken, _theirs.token);
      });

      testWidgets('some other square is said, and it keeps looking', (
        tester,
      ) async {
        await open(tester, camera: camera);
        await tap(tester, find.text('Scan the code'));
        sees('https://example.com/menu');
        await tester.pumpAndSettle();
        expect(
          find.textContaining('not a Washing Advice code'),
          findsOneWidget,
        );
        expect(picture, findsOneWidget);
      });

      testWidgets('no camera is said, and pasting still works', (tester) async {
        await open(tester, camera: camera);
        await tap(tester, find.text('Scan the code'));
        fails('The camera could not be opened.');
        await tester.pumpAndSettle();
        expect(picture, findsNothing);
        expect(find.text('The camera could not be opened.'), findsOneWidget);

        clipboard = _theirs.encode();
        await tap(tester, find.text('Paste the code'));
        expect(find.text('https://wash.example.com'), findsOneWidget);
      });

      testWidgets('a computer is not offered it', (tester) async {
        await open(tester);
        expect(find.text('Scan the code'), findsNothing);
      });
    });

    testWidgets('says what will be sent when there is a wardrobe here', (
      tester,
    ) async {
      await open(
        tester,
        at: '$linkRoute/${_theirs.encode()}',
        stored: {'backendUrl': linkedTo},
        wardrobe: [confidentItem(id: 'a', name: 'Tee')],
      );
      expect(find.textContaining('The 1 garment here will be'), findsOneWidget);
      expect(find.textContaining('Neither replaces the other'), findsOneWidget);
      expect(find.text('Save a backup first'), findsOneWidget);
      // And that the server it scans with would change as well.
      expect(find.textContaining(linkedTo), findsOneWidget);
    });

    testWidgets('a linked device is never moved by a code', (tester) async {
      await open(
        tester,
        at: '$linkRoute/${_theirs.encode()}',
        stored: linked(),
      );
      expect(find.text('This device is already linked'), findsOneWidget);
      expect(linkButton, findsNothing);
      expect(tick, findsNothing);

      // Nor by asking underneath the screen.
      expect(await container.read(pairingProvider).apply(_theirs), isFalse);
      expect(settings.syncToken, _mine);
      expect(settings.backendUrl, linkedTo);
      expect(sync.runs, 0);
    });

    testWidgets('its own code back again changes nothing', (tester) async {
      final own = PairingCode(server: Uri.parse('$linkedTo/'), token: _mine);
      await open(tester, at: '$linkRoute/${own.encode()}', stored: linked());
      expect(find.text('Already linked'), findsOneWidget);
    });

    testWidgets('the same wardrobe at a new address moves the server', (
      tester,
    ) async {
      final moved = PairingCode(server: _theirs.server, token: _mine);
      await open(
        tester,
        at: '$linkRoute/${moved.encode()}',
        stored: {
          ...linked(),
          'syncCursorRemote': '2026-08-01T00:00:00Z',
          'syncCursorLocal': '2026-08-01T00:00:00Z',
        },
      );
      expect(find.text('Move to this server?'), findsOneWidget);
      await container.read(pairingProvider).apply(moved);
      expect(settings.backendUrl, '${_theirs.server}');
      // The new server has none of it, so all of it has to go.
      expect(settings.pushedAt, isNull);
    });

    testWidgets('a server that does not answer is said, with a way on', (
      tester,
    ) async {
      reachable = false;
      await open(tester, at: '$linkRoute/${_theirs.encode()}');
      await tap(tester, tick);
      await tap(tester, linkButton);
      expect(find.text('Could not reach the server'), findsOneWidget);
      expect(settings.syncToken, isNull);

      await tap(tester, find.text('Link anyway, sync later'));
      expect(settings.syncToken, _theirs.token);
    });

    testWidgets('a bad code says why and changes nothing', (tester) async {
      await open(tester, at: '$linkRoute/WA1-nonsense');
      expect(find.textContaining('missing or changed'), findsOneWidget);
      expect(settings.syncToken, isNull);
    });

    testWidgets('a phone browser tab mentions the Home Screen app', (
      tester,
    ) async {
      await open(
        tester,
        at: '$linkRoute/${_theirs.encode()}',
        browserTab: true,
      );
      expect(find.textContaining('Home Screen'), findsOneWidget);
      await tap(tester, find.text('Copy the code'));
      expect(PairingCode.parse(clipboard!).token, _theirs.token);
    });
  });

  group('giving a code', () {
    testWidgets('the first device gets a key and then a code', (tester) async {
      await open(tester, stored: {'backendUrl': linkedTo});
      await tap(tester, find.text('Turn on sync'));
      expect(settings.syncToken, hasLength(48));
      expect(settings.backendUrl, linkedTo);

      expect(sync.runs, 1);

      await tap(tester, find.text('Copy the code'));
      final code = PairingCode.parse(clipboard!);
      expect(code.token, settings.syncToken);
      expect('${code.server}', linkedTo);
    });

    testWidgets('no key is made for a server that is not there', (
      tester,
    ) async {
      reachable = false;
      await open(tester, stored: {'backendUrl': linkedTo});
      await tap(tester, find.text('Turn on sync'));
      expect(find.textContaining('Could not reach'), findsOneWidget);
      expect(settings.syncToken, isNull);
    });

    testWidgets('nor for one the key could not safely travel to', (
      tester,
    ) async {
      await open(tester, stored: {'backendUrl': 'http://wash.example.com'});
      await tap(tester, find.text('Turn on sync'));
      expect(find.textContaining('needs an https://'), findsOneWidget);
      expect(settings.syncToken, isNull);
    });

    testWidgets('with no server set up, it asks for that first', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('Turn on sync'), findsNothing);
      expect(find.widgetWithText(TextField, 'Server address'), findsOneWidget);
    });

    testWidgets('the square is shown when asked for, and holds the link', (
      tester,
    ) async {
      await open(tester, stored: linked());
      expect(find.byType(QrView), findsNothing);
      await tap(tester, find.text('Show the code'));
      final data = tester.widget<QrView>(find.byType(QrView)).data;
      expect(Uri.parse(data).removeFragment().query, isEmpty);
      expect(PairingCode.parse(data).token, _mine);

      await tap(tester, find.text('Type it by hand'));
      final key = tester.widget<SelectableText>(find.byType(SelectableText));
      expect(
        PairingCode.typed(server: Uri.parse(linkedTo), key: key.data!).token,
        _mine,
      );
    });

    testWidgets('a localhost address comes with a warning', (tester) async {
      await open(
        tester,
        stored: {'syncToken': _mine, 'backendUrl': 'http://localhost:8000'},
      );
      expect(find.textContaining('means this device itself'), findsOneWidget);
    });
  });

  group('a new computer, filled from a phone', () {
    const windows = TargetPlatformVariant({TargetPlatform.windows});
    final show = find.widgetWithText(FilledButton, 'Show a code for my phone');

    /// The phone has used the code and sent what it has.
    void phoneSends(List<WardrobeItem> garments, {int photosToCome = 0}) {
      sync
        ..photos = PhotoReport(elsewhere: photosToCome)
        ..onRun = () =>
            container.read(wardrobeRepositoryProvider).saveAll(garments);
    }

    testWidgets('one button puts the code on screen', (tester) async {
      await open(tester, stored: {'backendUrl': linkedTo});
      await tap(tester, show);
      final data = tester.widget<QrView>(find.byType(QrView)).data;
      expect(PairingCode.parse(data).token, settings.syncToken);
      expect(find.textContaining('Waiting for your other'), findsOneWidget);
    }, variant: windows);

    testWidgets('it sees the clothes arrive without being touched', (
      tester,
    ) async {
      await open(tester, stored: {'backendUrl': linkedTo});
      await tap(tester, show);
      phoneSends([
        confidentItem(id: 'a', name: 'Tee'),
        confidentItem(id: 'b', name: 'Jeans'),
      ], photosToCome: 2);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 garments have arrived'), findsOneWidget);
      // The code is a key, and has done its work.
      expect(find.byType(QrView), findsNothing);
      expect(find.textContaining('Photos are still coming'), findsOneWidget);

      sync.photos = const PhotoReport(received: 2);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.textContaining('still coming'), findsNothing);

      await tap(tester, find.text('See my wardrobe'));
      expect(find.text('Tee'), findsOneWidget);
    }, variant: windows);

    testWidgets('a server asleep is said, and tried again', (tester) async {
      await open(tester, stored: {'backendUrl': linkedTo});
      await tap(tester, show);
      sync.fails = const SyncFailed('The server is asleep.', isRetryable: true);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('The server is asleep.'), findsOneWidget);

      sync.fails = null;
      phoneSends([confidentItem(id: 'a', name: 'Tee')]);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.textContaining('1 garment has arrived'), findsOneWidget);
    }, variant: windows);

    for (final text in [1.0, 2.0]) {
      testWidgets('a wide window has room for both, at text $text', (
        tester,
      ) async {
        await open(
          tester,
          stored: linked(),
          size: const Size(1280, 800),
          text: text,
        );
        await tap(tester, find.text('Show the code'));
        expect(
          tester.getTopLeft(find.byType(QrView)).dx,
          greaterThan(tester.getTopRight(find.text('Link another device')).dx),
        );
      }, variant: windows);
    }

    testWidgets('it stops looking when the code is hidden', (tester) async {
      await open(tester, stored: {'backendUrl': linkedTo});
      await tap(tester, show);
      await tap(tester, find.text('Hide the code'));
      final runs = sync.runs;
      await tester.pump(const Duration(minutes: 1));
      expect(sync.runs, runs);
    }, variant: windows);

    testWidgets('and puts the code away when nobody comes', (tester) async {
      await open(tester, stored: {'backendUrl': linkedTo});
      await tap(tester, show);
      for (var i = 0; i < 121; i++) {
        await tester.pump(const Duration(seconds: 5));
      }
      await tester.pumpAndSettle();
      expect(find.byType(QrView), findsNothing);
      expect(find.text('Show the code'), findsOneWidget);
    }, variant: windows);
  });

  group('in settings', () {
    const tall = Size(400, 7000);

    testWidgets('a linked device keeps its token out of sight', (tester) async {
      await open(tester, at: '/settings', stored: linked(), size: tall);
      expect(find.text('Sync now'), findsOneWidget);
      await tap(tester, find.text('Sync token'));
      expect(find.text(_mine), findsNothing);
      await tap(tester, find.text('Show the token'));
      expect(find.text(_mine), findsOneWidget);
    });

    testWidgets('the switch is kept', (tester) async {
      await open(tester, at: '/settings', stored: linked(), size: tall);
      await tap(tester, find.text('Sync by itself'));
      expect(settings.autoSync, isFalse);
      expect(container.read(autoSyncOnProvider), isFalse);
    });

    testWidgets('unlinking asks, then forgets the key and nothing else', (
      tester,
    ) async {
      await open(
        tester,
        at: '/settings',
        stored: linked(),
        wardrobe: [confidentItem(id: 'a', name: 'Tee')],
        size: tall,
      );
      await tap(tester, find.text('Sync token'));
      await tap(tester, find.text('Unlink this device'));
      await tap(tester, find.text('Cancel'));
      expect(settings.syncToken, _mine);

      await tap(tester, find.text('Unlink this device'));
      await tap(tester, find.widgetWithText(FilledButton, 'Unlink'));
      expect(settings.syncToken, isNull);
      expect(settings.backendUrl, linkedTo);
      expect(
        await container
            .read(wardrobeRepositoryProvider)
            .count(const WardrobeQuery.owned()),
        1,
      );
      expect(find.text('Link a device'), findsOneWidget);
    });

    testWidgets('deleting from the server asks first, then unlinks', (
      tester,
    ) async {
      await open(tester, at: '/settings', stored: linked(), size: tall);
      await tap(tester, find.text('Sync token'));
      final delete = find.text('Delete the copy on the server');
      await tap(tester, delete);
      await tap(tester, find.text('Cancel'));
      expect(sync.deletions, 0);
      expect(settings.syncToken, _mine);

      await tap(tester, delete);
      await tap(tester, find.text('Delete from server'));
      expect(sync.deletions, 1);
      expect(settings.syncToken, isNull);
    });

    testWidgets('a pairing code in the token field is not kept as a token', (
      tester,
    ) async {
      await open(tester, at: '/settings', size: tall);
      await tap(tester, find.text('Sync token'));
      await tester.enterText(
        find.widgetWithText(TextField, 'Sync token'),
        _theirs.encode(),
      );
      await tap(tester, find.text('Use this token'));
      expect(settings.syncToken, isNull);
      expect(find.text('Link this device?'), findsOneWidget);
    });

    testWidgets('a lost connection is said quietly', (tester) async {
      await open(tester, at: '/settings', stored: linked(), size: tall);
      sync.fails = const SyncFailed('no route to host', isRetryable: true);
      await tap(tester, find.text('Sync now'));
      expect(find.textContaining('try again by itself'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  testWidgets('the demo has none of this', (tester) async {
    await open(
      tester,
      at: '$linkRoute/${_theirs.encode()}',
      live: false,
      size: const Size(400, 7000),
    );
    expect(find.byType(LinkScreen), findsNothing);
    expect(container.read(incomingCodeProvider).take(), isNull);

    GoRouter.of(tester.element(find.byType(Scaffold).last)).go('/settings');
    await tester.pumpAndSettle();
    expect(find.textContaining('switched off here'), findsOneWidget);
    expect(find.text('Link a device'), findsNothing);
  });

  for (final (name, at, stored) in [
    ('asking for a code', linkRoute, <String, Object>{}),
    ('confirming', '$linkRoute/${_theirs.encode()}', <String, Object>{}),
    ('refusing', '$linkRoute/${_theirs.encode()}', linked()),
    ('sharing', linkRoute, linked()),
    ('settings', '/settings', linked()),
  ]) {
    testWidgets('$name fits a small phone at twice the text size', (
      tester,
    ) async {
      await open(
        tester,
        at: at,
        stored: stored,
        browserTab: true,
        size: const Size(320, 568),
        text: 2,
      );
      if (name == 'sharing') await tap(tester, find.text('Show the code'));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -20000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
