/// "Dry by": when the Drying pile should be dry, by where it is drying.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/features/laundry/dry_by_card.dart';
import 'package:washing_advice/features/laundry/laundry_controller.dart';

import '../support/fixtures.dart';

void main() {
  // Hung up at nine in the morning.
  final hungAt = DateTime(2026, 12, 9, 9);

  WardrobeItem hung(String id, String name, ItemType type, Map<Fiber, int> f) =>
      confidentItem(
        id: id,
        name: name,
        type: type,
        composition: f,
      ).copyWith(updatedAt: hungAt);

  Future<void> pump(
    WidgetTester tester,
    List<WardrobeItem> items, {
    required DateTime now,
    DryingOutlook? outlook,
    Map<ItemId, DateTime> since = const {},
  }) async {
    tester.view.physicalSize = const Size(500, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          dryByClockProvider.overrideWithValue(() => now),
          todaysDryingOutlookProvider.overrideWithValue(outlook),
          dryingSinceProvider.overrideWith((ref) => since),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(child: DryByCard(items: items)),
          ),
        ),
      ),
    );
  }

  testWidgets('gives a time for each place, naming the slowest garment', (
    tester,
  ) async {
    await pump(
      tester,
      [
        hung('tee', 'Polyester tee', ItemType.tShirt, {Fiber.polyester: 100}),
        hung('jeans', 'Jeans', ItemType.jeans, {Fiber.cotton: 100}),
      ],
      now: DateTime(2026, 12, 9, 10),
      outlook: DryingOutlook.good,
    );

    expect(find.text('Dry by'), findsOneWidget);
    expect(find.textContaining('On the line outside: about'), findsOneWidget);
    expect(find.textContaining('Indoors on a rack: '), findsOneWidget);
    expect(find.textContaining('Jeans takes longest'), findsWidgets);
  });

  testWidgets('leaves the line out on a day for drying indoors', (
    tester,
  ) async {
    await pump(
      tester,
      [
        hung('tee', 'Tee', ItemType.tShirt, {Fiber.cotton: 100}),
      ],
      now: DateTime(2026, 12, 9, 10),
      outlook: DryingOutlook.poor,
    );

    expect(find.textContaining('On the line outside'), findsNothing);
    expect(find.textContaining('Indoors on a rack'), findsOneWidget);
  });

  testWidgets('says when it should be dry already', (tester) async {
    await pump(tester, [
      hung('tee', 'Tee', ItemType.tShirt, {Fiber.cotton: 100}),
    ], now: DateTime(2026, 12, 10, 9));

    expect(find.text('Indoors on a rack: should be dry now'), findsOneWidget);
  });

  testWidgets('a slow load runs into tomorrow', (tester) async {
    await pump(tester, [
      hung('coat', 'Down coat', ItemType.coat, {Fiber.down: 100}),
    ], now: DateTime(2026, 12, 9, 10));

    expect(
      find.textContaining('Indoors on a rack: tomorrow about'),
      findsOneWidget,
    );
  });

  testWidgets('counts from when it was hung up, not from its last edit', (
    tester,
  ) async {
    // Renamed at noon the next day: still dry since the evening before.
    final tee = hung('tee', 'Tee', ItemType.tShirt, {
      Fiber.cotton: 100,
    }).copyWith(updatedAt: DateTime(2026, 12, 10, 12));
    await pump(
      tester,
      [tee],
      now: DateTime(2026, 12, 10, 12),
      since: {tee.id: hungAt},
    );
    await tester.pump();

    expect(find.text('Indoors on a rack: should be dry now'), findsOneWidget);
  });

  test('when it was hung up comes from the history', () async {
    final repository = InMemoryWardrobeRepository();
    final container = ProviderContainer(
      overrides: [
        wardrobeRepositoryProvider.overrideWithValue(repository),
        eventLogProvider.overrideWithValue(InMemoryEventLog()),
      ],
    );
    addTearDown(container.dispose);
    final tee = confidentItem(
      id: 'tee',
      name: 'Tee',
      lifecycle: LifecycleState.beingWashed,
    );
    await repository.save(tee);
    container.listen(ownedItemsProvider, (_, _) {});
    await container.read(laundryControllerProvider).move([
      tee.id,
    ], LifecycleState.beingDried);
    final moved = (await repository.byId(tee.id))!;
    await repository.save(
      moved.copyWith(updatedAt: moved.updatedAt.add(const Duration(days: 1))),
    );
    await pumpEventQueue();

    final since = await container.read(dryingSinceProvider.future);
    expect(since[tee.id], moved.updatedAt);
  });
}
