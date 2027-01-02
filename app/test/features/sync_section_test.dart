/// What the sync section says while it waits.
///
/// A free-tier server that has gone to sleep takes the better part of a
/// minute to answer. "Syncing…" alone for that long reads as a hang, and the
/// next thing somebody does is change a setting that was never wrong.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/features/sync/photo_transfer.dart';
import 'package:washing_advice/features/sync/sync_controller.dart';
import 'package:washing_advice/features/sync/sync_section.dart';

void main() {
  testWidgets('a slow sync explains itself after a few seconds', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'syncToken': 'a' * 48});
    final settings = SettingsStore(await SharedPreferences.getInstance());

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          liveAppProvider.overrideWithValue(true),
          settingsStoreProvider.overrideWithValue(settings),
          syncControllerProvider.overrideWith(_Stuck.new),
        ],
        child: const MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: SyncSection())),
        ),
      ),
    );

    expect(find.text('Syncing…'), findsOneWidget);

    await tester.pump(const Duration(seconds: 9));

    expect(find.textContaining('up to a minute to wake'), findsOneWidget);
  });

  for (final (name, state, said) in [
    (
      'how far photos have got',
      const SyncRunning(photos: PhotoProgress(done: 3, total: 80)),
      'Syncing photos, 3 of 80…',
    ),
    (
      'what arrived, when only photos did',
      SyncDone(_nothingNew, photos: const PhotoReport(received: 2, total: 2)),
      'Garments up to date. 2 photos received.',
    ),
    (
      'that only photos are still to come, when the garments went through',
      const SyncFailed(
        'Your garments are synced, but only 3 of 9 photos.',
        isRetryable: true,
        garmentsSynced: true,
      ),
      'Some photos are still to come. It will carry on by itself.',
    ),
    (
      'which photos did not fit',
      SyncDone(_nothingNew, photos: const PhotoReport(noRoom: 4, total: 4)),
      'The server has no room left: 4 photos not sent.',
    ),
    (
      'nothing about photos when there is nothing to say',
      SyncDone(_nothingNew),
      'Up to date.',
    ),
  ]) {
    testWidgets('says $name', (tester) async {
      SharedPreferences.setMockInitialValues({'syncToken': 'a' * 48});
      final settings = SettingsStore(await SharedPreferences.getInstance());
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            liveAppProvider.overrideWithValue(true),
            settingsStoreProvider.overrideWithValue(settings),
            syncControllerProvider.overrideWith((ref) => _Fixed(ref, state)),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: SyncSection())),
          ),
        ),
      );
      expect(find.text(said), findsOneWidget);
    });
  }
}

final _nothingNew = SyncReport(
  pulled: 0,
  pushed: 0,
  merged: const {},
  at: DateTime.utc(2026, 8),
);

class _Fixed extends SyncController {
  _Fixed(super.ref, SyncState fixed) {
    state = fixed;
  }
}

/// A sync that never finishes.
class _Stuck extends SyncController {
  _Stuck(super.ref) {
    state = const SyncRunning();
  }
}
