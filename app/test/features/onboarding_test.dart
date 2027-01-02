/// The first run: who sees it, what it offers, and what an app with no server
/// says instead of a refused connection.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/data/api/ai_gateway.dart';
import 'package:washing_advice/data/backup/backup_files_port.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/laundry/evening_nudge.dart';
import 'package:washing_advice/features/onboarding/first_run.dart';
import 'package:washing_advice/features/onboarding/server_setup_screen.dart';
import 'package:washing_advice/features/onboarding/welcome_screen.dart';
import 'package:washing_advice/features/settings/server_address.dart';
import 'package:washing_advice/features/sync/link_screen.dart';
import 'package:washing_advice/features/wardrobe/wardrobe_screen.dart';
import 'package:washing_advice/main.dart';

import '../support/fixtures.dart';
import '../support/recording_nudges.dart';

void main() {
  late ProviderContainer container;
  late SettingsStore settings;

  Future<void> make({
    Map<String, Object> stored = const {},
    WardrobeRepository? wardrobe,
    bool live = true,
    AiGateway? gateway,
    bool browserTab = false,
  }) async {
    SharedPreferences.setMockInitialValues(stored);
    settings = SettingsStore(await SharedPreferences.getInstance());
    container = ProviderContainer(
      overrides: [
        liveAppProvider.overrideWithValue(live),
        settingsStoreProvider.overrideWithValue(settings),
        wardrobeRepositoryProvider.overrideWithValue(
          wardrobe ?? InMemoryWardrobeRepository(),
        ),
        outfitRepositoryProvider.overrideWithValue(InMemoryOutfitRepository()),
        eventLogProvider.overrideWithValue(InMemoryEventLog()),
        imageStoreProvider.overrideWithValue(MemoryImageStore()),
        nudgesProvider.overrideWithValue(RecordingNudges()),
        backupFilesProvider.overrideWithValue(_NoFile()),
        phoneBrowserTabProvider.overrideWithValue(browserTab),
        if (gateway != null) aiGatewayProvider.overrideWithValue(gateway),
      ],
    );
    addTearDown(container.dispose);
  }

  Future<void> open(
    WidgetTester tester, {
    String at = welcomeRoute,
    Size size = const Size(400, 1400),
    double text = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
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
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  group('who is new', () {
    test('an empty app with nothing set up', () async {
      await make();
      expect(await needsWelcome(container), isTrue);
      // Asking is not seeing: closed half way, it is offered again.
      expect(settings.welcomed, isFalse);
    });

    test('nobody with a wardrobe, and it is not asked again', () async {
      await make(
        wardrobe: InMemoryWardrobeRepository([
          confidentItem(id: 'a', name: 'Tee'),
        ]),
      );
      expect(await needsWelcome(container), isFalse);
      expect(settings.welcomed, isTrue);
    });

    test('nobody whose wardrobe is empty because they emptied it', () async {
      await make(
        wardrobe: InMemoryWardrobeRepository([
          confidentItem(
            id: 'a',
            name: 'Tee',
            lifecycle: LifecycleState.removed,
          ),
        ]),
      );
      expect(await needsWelcome(container), isFalse);
    });

    test('nobody who has linked it or set up a server', () async {
      await make(stored: {'syncToken': 't' * 48});
      expect(await needsWelcome(container), isFalse);
      await make(stored: {'backendUrl': 'https://a.example'});
      expect(await needsWelcome(container), isFalse);
    });

    test('nobody whose wardrobe would not open, and nothing is '
        'recorded', () async {
      await make(wardrobe: _Broken());
      expect(await needsWelcome(container), isFalse);
      expect(settings.welcomed, isFalse);
    });

    test('and it does not hold up the first frame for ever', () async {
      await make(wardrobe: _Stuck());
      expect(
        await needsWelcome(
          container,
          patience: const Duration(milliseconds: 10),
        ),
        isFalse,
      );
    });
  });

  testWidgets('skipping goes to the wardrobe, and is the last of it', (
    tester,
  ) async {
    await make();
    await open(tester);
    await tap(tester, find.text('Skip'));
    expect(find.byType(WardrobeScreen), findsOneWidget);
    expect(settings.welcomed, isTrue);
    expect(await needsWelcome(container), isFalse);
  });

  testWidgets('starting fresh offers a server, which can wait', (tester) async {
    await make();
    await open(tester);
    await tap(tester, find.text('Start fresh'));
    expect(find.byType(ServerSetupScreen), findsOneWidget);
    await tap(tester, find.text('Not now'));
    expect(find.byType(WardrobeScreen), findsOneWidget);
    expect(settings.hasSavedBackendUrl, isFalse);
  });

  testWidgets('starting fresh goes straight in when there is a server', (
    tester,
  ) async {
    await make(stored: {'backendUrl': 'https://a.example'});
    await open(tester);
    await tap(tester, find.text('Start fresh'));
    expect(find.byType(WardrobeScreen), findsOneWidget);
  });

  testWidgets('linking can be backed out of', (tester) async {
    await make();
    await open(tester);
    await tap(tester, find.text('Link to my other device'));
    expect(find.byType(LinkScreen), findsOneWidget);
    await tap(tester, find.byType(BackButton));
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(settings.welcomed, isFalse);
  });

  testWidgets('a restore that is called off stays on the page', (tester) async {
    await make();
    await open(tester);
    await tap(tester, find.text('Restore a backup'));
    expect(find.byType(WelcomeScreen), findsOneWidget);
    expect(settings.welcomed, isFalse);
  });

  testWidgets('a phone browser tab points to the Home Screen app', (
    tester,
  ) async {
    await make();
    await open(tester);
    expect(find.textContaining('Home Screen'), findsNothing);
    await make(browserTab: true);
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.textContaining('Home Screen'), findsOneWidget);
  });

  testWidgets('a keyboard is enough to get through it', (tester) async {
    await make();
    await open(tester);
    // Skip is first, then Start fresh.
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byType(ServerSetupScreen), findsOneWidget);
  });

  testWidgets('the demo is never welcomed, even by address', (tester) async {
    await make(live: false);
    await open(tester);
    expect(find.byType(WelcomeScreen), findsNothing);
    expect(find.byType(WardrobeScreen), findsOneWidget);
    expect(find.text('Set up a server'), findsNothing);
  });

  group('the server', () {
    testWidgets('answers, and the way on says done', (tester) async {
      await make(gateway: _Gateway(reachable: true));
      await open(tester, at: '/server?first=1');
      await tester.enterText(find.byType(TextField), 'my.example.com');
      await tap(tester, find.text('Save and test'));
      expect(find.text('Connected'), findsOneWidget);
      expect(settings.backendUrl, 'https://my.example.com');
      await tap(tester, find.text('Done'));
      expect(find.byType(WardrobeScreen), findsOneWidget);
    });

    testWidgets('does not answer, and it says what to look at', (tester) async {
      await make(gateway: _Gateway(reachable: false));
      await open(tester, at: '/server');
      await tester.enterText(find.byType(TextField), 'localhost:8000');
      await tap(tester, find.text('Save and test'));
      expect(find.text('Could not reach the server'), findsOneWidget);
      expect(find.textContaining('means this device itself'), findsOneWidget);
      expect(find.text('Not now'), findsOneWidget);
    });

    testWidgets('nonsense is refused and not saved', (tester) async {
      await make(gateway: _Gateway(reachable: true));
      await open(tester, at: '/server');
      await tester.enterText(find.byType(TextField), 'ftp://x y');
      await tap(tester, find.text('Save and test'));
      expect(find.textContaining('does not look like'), findsOneWidget);
      expect(settings.hasSavedBackendUrl, isFalse);
    });

    testWidgets('is asked for before photographs are taken', (tester) async {
      await make();
      await open(tester, at: '/');
      await tap(tester, find.text('Add'));
      await tap(tester, find.text('Set up a server first'));
      expect(find.byType(ServerSetupScreen), findsOneWidget);
    });

    testWidgets('is not asked for once there is one', (tester) async {
      await make(stored: {'backendUrl': 'https://a.example'});
      await open(tester, at: '/');
      expect(find.text('Set up a server'), findsNothing);
      await tap(tester, find.text('Add'));
      expect(find.text('Set up a server first'), findsNothing);
      expect(find.text('One garment'), findsOneWidget);
    });

    test('what people type becomes an address', () {
      for (final (typed, address) in [
        ('', ''),
        ('wash.example.com', 'https://wash.example.com'),
        ('wash.example.com/api', 'https://wash.example.com/api'),
        ('localhost:8000', 'http://localhost:8000'),
        ('192.168.1.5:8000', 'http://192.168.1.5:8000'),
        (' https://a.example ', 'https://a.example'),
        ('http://a.example', 'http://a.example'),
      ]) {
        expect(readServerAddress(typed).address, address, reason: typed);
      }
      for (final typed in [
        'not a server',
        'https://',
        'ftp://a.example',
        'https://me:pw@a.example',
        'https://a.example/?x=1',
        '://',
      ]) {
        final read = readServerAddress(typed);
        expect(read.address, isNull, reason: typed);
        expect(read.problem, isNotNull, reason: typed);
      }
    });

    test(
      'a saved address beats the default, and empty takes it back',
      () async {
        await make();
        expect(settings.backendUrl, defaultBackendUrl);
        await settings.setBackendUrl('https://a.example');
        expect(settings.backendUrl, 'https://a.example');
        await settings.setBackendUrl('  ');
        expect(settings.hasSavedBackendUrl, isFalse);
        expect(settings.backendUrl, defaultBackendUrl);
      },
    );

    test('with none set up, a failed scan says so in words', () async {
      AiGateway failing({required bool chosen}) => AiGateway(
        baseUrl: Uri.parse('http://localhost:8000/'),
        serverChosen: chosen,
        client: MockClient((_) async => throw http.ClientException('refused')),
      );
      Future<Object?> message(AiGateway gateway) async {
        try {
          await gateway.scanGarment([
            ScanImage(bytes: Uint8List(1), mimeType: 'image/jpeg'),
          ]);
        } on ScanFailure catch (failure) {
          return failure.message;
        }
        return null;
      }

      final unset = await message(failing(chosen: false));
      expect(unset, contains('No server is set up yet'));
      expect(unset, isNot(contains('refused')));
      expect(await message(failing(chosen: true)), contains('refused'));
    });
  });

  for (final at in [welcomeRoute, '/server?first=1']) {
    testWidgets('$at fits a small phone at twice the text size', (
      tester,
    ) async {
      await make();
      await open(tester, at: at, size: const Size(320, 568), text: 2);
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -20000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}

class _Gateway extends AiGateway {
  _Gateway({required this.reachable})
    : super(baseUrl: Uri.parse('https://x.example/'));

  final bool reachable;

  @override
  Future<({bool reachable, String status, String? problem})> health() async => (
    reachable: reachable,
    status: reachable ? 'ok' : 'unreachable',
    problem: null,
  );
}

class _NoFile implements BackupFiles {
  @override
  dynamic noSuchMethod(Invocation invocation) => invocation.memberName == #pick
      ? Future<PickedBackupFile?>.value()
      : super.noSuchMethod(invocation);
}

/// A wardrobe that is there and will not open.
class _Broken implements WardrobeRepository {
  @override
  Future<int> count(WardrobeQuery query) async => throw StateError('no');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One that never answers.
class _Stuck implements WardrobeRepository {
  @override
  Future<int> count(WardrobeQuery query) => Completer<int>().future;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
