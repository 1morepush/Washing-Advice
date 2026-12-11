/// The Wardrobe's weekly "Back up now" card: when it shows, what it says,
/// and that "Later" puts it away for a week and is remembered.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/core/theme.dart';
import 'package:washing_advice/features/backup/backup_card.dart';

import '../support/fixtures.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 9);

  List<WardrobeItem> garments(int count, {DateTime? updatedAt}) => [
    for (var i = 0; i < count; i++)
      confidentItem(
        id: 'g$i',
        name: 'Garment $i',
      ).copyWith(updatedAt: updatedAt ?? DateTime.utc(2026, 11, 1)),
  ];

  Future<SettingsStore> pump(
    WidgetTester tester, {
    required List<WardrobeItem> owned,
    Map<String, Object> prefs = const {},
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    final store = SettingsStore(await SharedPreferences.getInstance());
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(store),
          ownedItemsProvider.overrideWith((ref) => Stream.value(owned)),
          backupCardClockProvider.overrideWithValue(() => now),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          // As the Wardrobe holds it: above the list, free to shrink.
          home: const Scaffold(
            body: Column(
              children: [
                Flexible(child: SingleChildScrollView(child: BackupCard())),
                Expanded(child: Placeholder()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return store;
  }

  testWidgets('offers a first backup of a wardrobe worth keeping', (
    tester,
  ) async {
    await pump(tester, owned: garments(5));

    expect(find.text('Back up your wardrobe'), findsOneWidget);
    expect(find.textContaining('never been backed up'), findsOneWidget);
    expect(find.text('Back up now'), findsOneWidget);
  });

  testWidgets('says nothing about a wardrobe of two garments', (tester) async {
    await pump(tester, owned: garments(2));
    expect(find.text('Back up your wardrobe'), findsNothing);
  });

  final twelveDaysAgo = {
    'lastBackupAt': now.subtract(const Duration(days: 12)).toIso8601String(),
  };

  testWidgets('a week after a backup, says nothing if nothing changed', (
    tester,
  ) async {
    await pump(tester, owned: garments(5), prefs: twelveDaysAgo);
    expect(find.text('Back up your wardrobe'), findsNothing);
  });

  testWidgets('a week after a backup, asks once something has changed', (
    tester,
  ) async {
    await pump(
      tester,
      owned: garments(5, updatedAt: now.subtract(const Duration(days: 2))),
      prefs: twelveDaysAgo,
    );
    expect(
      find.text(
        'Your wardrobe has changed since its last backup, 12 days ago.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Later puts it away for a week, and remembers', (tester) async {
    final store = await pump(tester, owned: garments(5));

    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();

    expect(find.text('Back up your wardrobe'), findsNothing);
    expect(store.backupCardSnoozedUntil, now.add(backupCardSnooze));
  });

  testWidgets('fits 320 wide at a large text size', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await pump(tester, owned: garments(5));
    expect(tester.takeException(), isNull);
  });
}
