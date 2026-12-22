/// The wardrobe screen.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/features/backup/backup_card.dart';
import 'package:washing_advice/features/backup/backup_controller.dart';
import 'package:washing_advice/features/wardrobe/wardrobe_screen.dart';

import '../support/fixtures.dart';

void main() {
  late InMemoryWardrobeRepository repository;

  setUp(() => repository = InMemoryWardrobeRepository());

  Future<void> pump(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [wardrobeRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: WardrobeScreen()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the garments fill the screen when no card is showing', (
    tester,
  ) async {
    // A Flexible above the list for the backup and swap cards was given half
    // the screen whatever it held, so on a phone the wardrobe stopped halfway
    // down with black below it.
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (var i = 0; i < 12; i++) {
      await repository.save(confidentItem(id: 'tee$i', name: 'Tee $i'));
    }
    await pump(tester);

    final scroller = find.byType(CustomScrollView);
    final body = tester.getRect(find.byType(Scaffold).first);
    expect(tester.getRect(scroller).bottom, closeTo(body.bottom, 1));
    expect(tester.getRect(scroller).height, greaterThan(body.height * 0.6));
  });

  testWidgets('a card and the keyboard fit a small phone together', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(375, 667);
    tester.view.devicePixelRatio = 1;
    // Searching: the keyboard takes most of what the card's cap was measured
    // against when that was the whole screen.
    tester.view.viewInsets = const FakeViewPadding(bottom: 340);
    addTearDown(tester.view.reset);
    await repository.save(confidentItem(id: 'tee', name: 'Tee'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wardrobeRepositoryProvider.overrideWithValue(repository),
          showBackupCardProvider.overrideWithValue(true),
          lastBackupAtProvider.overrideWith((ref) => null),
        ],
        child: const MaterialApp(home: WardrobeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Back up your wardrobe'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with everything packed away it says so, and shows it', (
    tester,
  ) async {
    await repository.save(
      confidentItem(
        id: 'coat',
        name: 'Wool coat',
        lifecycle: LifecycleState.stored,
      ),
    );
    await pump(tester);

    expect(find.text('Everything is packed away'), findsOneWidget);
    expect(find.text('Nothing matches'), findsNothing);
    await tester.tap(find.text('Show packed away'));
    await tester.pumpAndSettle();

    expect(find.text('1 item'), findsOneWidget);
  });

  group('adding garments', () {
    testWidgets('there is one add button, not a stack of mystery circles', (
      tester,
    ) async {
      // Two unlabelled circles above a labelled button left the corner saying
      // nothing about what either did — you had to long press for a tooltip.
      await pump(tester);

      expect(find.byType(FloatingActionButton), findsOneWidget);
      // Sorting a pile is a laundry job and lives on the Laundry tab.
      expect(find.text('Sort laundry'), findsNothing);
    });

    testWidgets('it asks which job this is, in words', (tester) async {
      await pump(tester);

      await tester.tap(find.byTooltip('Add garments'));
      await tester.pumpAndSettle();

      expect(find.text('One garment'), findsOneWidget);
      expect(find.text('Several garments'), findsOneWidget);
    });

    testWidgets('one way is a photo of you wearing them, with its reason', (
      tester,
    ) async {
      await pump(tester);

      await tester.tap(find.byTooltip('Add garments'));
      await tester.pumpAndSettle();

      expect(find.text('From a photo of me'), findsOneWidget);
      expect(find.textContaining('wearing your clothes'), findsOneWidget);
    });

    testWidgets('and says what the bulk one saves you', (tester) async {
      // The reason somebody standing over a laundry basket would pick it, and
      // not something they should have to discover by trying it.
      await pump(tester);

      await tester.tap(find.byTooltip('Add garments'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining('No waiting between garments'),
        findsOneWidget,
      );
    });
  });

  testWidgets('renders the items already in the wardrobe', (tester) async {
    await repository.saveAll([
      _item(id: 'a', name: 'Charcoal merino jumper'),
      _item(id: 'b', name: 'White cotton tee'),
    ]);

    await pump(tester);

    // The screen must show what is already stored on its very first frame.
    // A list that only fills in after the next write would look empty on
    // launch, which is what this catches.
    expect(find.text('Charcoal merino jumper'), findsOneWidget);
    expect(find.text('White cotton tee'), findsOneWidget);
    expect(find.text('2 items'), findsOneWidget);
  });

  testWidgets('an empty wardrobe says so rather than spinning', (tester) async {
    await pump(tester);

    expect(find.text('Your wardrobe is empty'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('a filter that matches nothing offers to clear itself', (
    tester,
  ) async {
    await repository.save(_item(id: 'a', name: 'Charcoal merino jumper'));

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wardrobeRepositoryProvider.overrideWithValue(repository),
          wardrobeQueryProvider.overrideWith(
            (ref) => const WardrobeQuery(text: 'nothing matches this'),
          ),
        ],
        child: const MaterialApp(home: WardrobeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Distinct from an empty wardrobe: the user has items, and telling them
    // they own nothing would be both wrong and alarming.
    expect(find.text('Nothing matches'), findsOneWidget);
    expect(find.text('Clear filters'), findsOneWidget);
  });
}

WardrobeItem _item({required String id, required String name}) {
  final now = DateTime.utc(2026, 8, 5);
  return WardrobeItem(
    id: ItemId(id),
    name: name,
    type: Confident(
      ItemType.sweater,
      confidence: 0.9,
      source: Provenance.aiInference,
    ),
    composition: Confident(
      FabricComposition(const {Fiber.wool: 100}),
      confidence: 0.9,
      source: Provenance.tagScan,
    ),
    colors: Confident(
      ColorPalette([ItemColor.fromHex('#3C3F44', name: 'Charcoal')]),
      confidence: 0.9,
      source: Provenance.aiInference,
    ),
    care: const CareProfile.unknown(),
    addedAt: now,
    updatedAt: now,
  );
}
