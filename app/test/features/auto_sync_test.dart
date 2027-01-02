/// When the app syncs by itself, and when it holds back.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/features/sync/auto_sync.dart';
import 'package:washing_advice/features/sync/photo_transfer.dart';
import 'package:washing_advice/features/sync/sync_controller.dart';

import '../support/fake_sync.dart';
import '../support/fixtures.dart';

WardrobeItem _tee({required String id, required DateTime updatedAt}) =>
    confidentItem(id: id, name: id).copyWith(updatedAt: updatedAt);

void main() {
  late InMemoryWardrobeRepository wardrobe;
  late SettingsStore settings;
  late ProviderContainer container;
  late FakeSync sync;

  /// Starts the app, linked unless told otherwise, and returns once the
  /// opening sync has been and gone.
  Future<void> start(
    WidgetTester tester, {
    bool linked = true,
    bool auto = true,
    bool settle = true,
  }) async {
    SharedPreferences.setMockInitialValues({
      if (linked) 'syncToken': 't' * 48,
      if (!auto) 'autoSync': false,
      'backendUrl': 'https://wash.example.com',
    });
    settings = SettingsStore(await SharedPreferences.getInstance());
    wardrobe = InMemoryWardrobeRepository();
    container = ProviderContainer(
      overrides: [
        settingsStoreProvider.overrideWithValue(settings),
        wardrobeRepositoryProvider.overrideWithValue(wardrobe),
        eventLogProvider.overrideWithValue(InMemoryEventLog()),
        autoSyncClockProvider.overrideWithValue(tester.binding.clock.now),
        syncControllerProvider.overrideWith(
          (ref) => sync = FakeSync(ref, now: tester.binding.clock.now),
        ),
      ],
    );
    container.read(syncControllerProvider);
    addTearDown(container.dispose);
    container.read(autoSyncProvider).start();
    if (settle) {
      await tester.pump(AutoSync.openingDelay);
      // Past the emission that the sync's own refresh causes, and its wait.
      await tester.pump(AutoSync.settleDelay * 2);
      await tester.pump(AutoSync.settleDelay * 2);
    }
  }

  Future<void> edit(WidgetTester tester, String id) async {
    await wardrobe.save(_tee(id: id, updatedAt: tester.binding.clock.now()));
    await tester.pump();
  }

  void lifecycle(WidgetTester tester, List<AppLifecycleState> states) =>
      states.forEach(tester.binding.handleAppLifecycleStateChanged);

  const away = [AppLifecycleState.inactive, AppLifecycleState.hidden];
  const back = [AppLifecycleState.inactive, AppLifecycleState.resumed];

  /// Every test ends by stopping it, so no timer outlives the test.
  Future<void> stop(WidgetTester tester) async {
    container.read(autoSyncProvider).stop();
    // A moment, and not only a frame: Riverpod tidies up on a timer of its own.
    await tester.pump(const Duration(milliseconds: 1));
  }

  testWidgets('a device that is not linked never tries', (tester) async {
    await start(tester, linked: false);
    await edit(tester, 'a');
    await tester.pump(const Duration(hours: 1));
    expect(sync.runs, 0);
    await stop(tester);
  });

  testWidgets('syncs once on opening, and then leaves itself alone', (
    tester,
  ) async {
    await start(tester);
    expect(sync.runs, 1);
    await tester.pump(const Duration(hours: 3));
    expect(sync.runs, 1);
    await stop(tester);
  });

  testWidgets('several changes together are one sync, after a pause', (
    tester,
  ) async {
    await start(tester);
    for (final id in ['a', 'b', 'c']) {
      await edit(tester, id);
      await tester.pump(const Duration(seconds: 3));
    }
    expect(sync.runs, 1);
    await tester.pump(AutoSync.settleDelay);
    expect(sync.runs, 2);
    await stop(tester);
  });

  testWidgets('what a sync writes does not start another', (tester) async {
    await start(tester);
    // A garment from the other device, changed there before this one last sent.
    final before = tester.binding.clock.now().subtract(const Duration(days: 2));
    sync.onRun = () => wardrobe.save(_tee(id: 'theirs', updatedAt: before));
    await edit(tester, 'mine');
    await tester.pump(AutoSync.settleDelay);
    expect(sync.runs, 2);

    await tester.pump(const Duration(hours: 1));
    expect(sync.runs, 2);
    await stop(tester);
  });

  testWidgets('nor does a garment stamped by a clock that runs fast', (
    tester,
  ) async {
    await start(tester);
    final ahead = tester.binding.clock.now().add(const Duration(days: 2));
    sync.onRun = () => wardrobe.save(_tee(id: 'fast', updatedAt: ahead));
    await edit(tester, 'mine');
    for (var i = 0; i < 100; i++) {
      await tester.pump(AutoSync.settleDelay);
    }
    // The edit, and at most one more to be sure of the newcomer.
    expect(sync.runs, lessThanOrEqualTo(3));
    await stop(tester);
  });

  testWidgets('a change made while one is running is sent after it', (
    tester,
  ) async {
    await start(tester);
    sync.takes = const Duration(seconds: 20);
    await edit(tester, 'a');
    await tester.pump(AutoSync.settleDelay);
    expect(container.read(syncControllerProvider), isA<SyncRunning>());
    await edit(tester, 'b');
    await tester.pump(const Duration(seconds: 20));
    await tester.pump(AutoSync.settleDelay);
    expect(sync.runs, 3);
    await tester.pump(const Duration(seconds: 60));
    expect(sync.runs, 3);
    await stop(tester);
  });

  testWidgets('failing, it waits longer each time, and starts over after', (
    tester,
  ) async {
    await start(tester, settle: false);
    sync.fails = const SyncFailed('no signal', isRetryable: true);
    await tester.pump(AutoSync.openingDelay);
    expect(sync.runs, 1);

    var runs = 1;
    for (final wait in [...AutoSync.retryDelays, AutoSync.retryDelays.last]) {
      await tester.pump(wait - const Duration(seconds: 1));
      expect(sync.runs, runs, reason: 'not before $wait');
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(sync.runs, ++runs, reason: 'after $wait');
    }

    // A change does not jump the queue: the retry will carry it.
    await edit(tester, 'a');
    await tester.pump(AutoSync.settleDelay);
    expect(sync.runs, runs);

    sync.fails = null;
    await tester.pump(AutoSync.retryDelays.last);
    expect(sync.runs, ++runs);
    await tester.pump(const Duration(hours: 2));
    expect(sync.runs, runs);
    await stop(tester);
  });

  testWidgets('a refusal is not repeated until something has changed', (
    tester,
  ) async {
    await start(tester, settle: false);
    sync.fails = const SyncFailed('token rejected', isRetryable: false);
    await tester.pump(AutoSync.openingDelay);
    await edit(tester, 'a');
    await tester.pump(const Duration(minutes: 30));
    lifecycle(tester, [...away, ...back]);
    await tester.pump();
    expect(sync.runs, 1);

    // A new server address is something that has changed.
    sync.fails = null;
    container.read(backendUrlProvider.notifier).state = 'https://b.example';
    await tester.pump();
    await tester.pump(AutoSync.openingDelay);
    expect(sync.runs, 2);
    await stop(tester);
  });

  testWidgets('coming back syncs, but not at every glance away', (
    tester,
  ) async {
    await start(tester, settle: false);
    await tester.pump(AutoSync.openingDelay);
    lifecycle(tester, [...away, ...back]);
    await tester.pump();
    expect(sync.runs, 1);

    await tester.pump(AutoSync.resumeGap);
    lifecycle(tester, [...away, ...back]);
    await tester.pump();
    expect(sync.runs, 2);
    await stop(tester);
  });

  testWidgets('putting the phone away sends what was waiting', (tester) async {
    await start(tester);
    await edit(tester, 'a');
    lifecycle(tester, away);
    await tester.pump();
    expect(sync.runs, 2);
    lifecycle(tester, back);
    await tester.pump();
    await stop(tester);
  });

  testWidgets('photos the other device has not sent yet are looked for', (
    tester,
  ) async {
    await start(tester, settle: false);
    sync.photos = const PhotoReport(elsewhere: 2);
    await tester.pump(AutoSync.openingDelay);
    await tester.pump();
    expect(sync.runs, 1);

    await tester.pump(AutoSync.lookAgainDelays[0]);
    await tester.pump();
    expect(sync.runs, 2);

    // They came, and there is nothing left to look for.
    sync.photos = const PhotoReport(received: 2, total: 2);
    await tester.pump(AutoSync.lookAgainDelays[1]);
    await tester.pump();
    expect(sync.runs, 3);
    await tester.pump(const Duration(hours: 2));
    expect(sync.runs, 3);
    await stop(tester);
  });

  testWidgets('but not for ever', (tester) async {
    await start(tester, settle: false);
    sync.photos = const PhotoReport(elsewhere: 1);
    await tester.pump(AutoSync.openingDelay);
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(minutes: 30));
    }
    expect(sync.runs, 1 + AutoSync.lookAgainDelays.length);
    await stop(tester);
  });

  testWidgets('the switch stops it at once, and starts it again', (
    tester,
  ) async {
    await start(tester, auto: false);
    await edit(tester, 'a');
    await tester.pump(const Duration(hours: 1));
    lifecycle(tester, [...away, ...back]);
    await tester.pump();
    expect(sync.runs, 0);

    container.read(autoSyncOnProvider.notifier).state = true;
    await tester.pump();
    await tester.pump(AutoSync.openingDelay);
    expect(sync.runs, 1);

    await edit(tester, 'b');
    container.read(autoSyncOnProvider.notifier).state = false;
    await tester.pump(const Duration(hours: 1));
    expect(sync.runs, 1);
    await stop(tester);
  });

  testWidgets('with the switch off, a failed "Sync now" is not retried', (
    tester,
  ) async {
    await start(tester, auto: false);
    sync.fails = const SyncFailed('no signal', isRetryable: true);
    await sync.run();
    await tester.pump(const Duration(hours: 2));
    expect(sync.runs, 1);
    await stop(tester);
  });
}
