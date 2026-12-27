/// Undo, from the tap to the counters.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/features/history/undo.dart';
import 'package:washing_advice/features/laundry/laundry_controller.dart';
import 'package:washing_advice/features/laundry/worn_today_controller.dart';
import 'package:washing_advice/features/outfits/outfit_controller.dart';

import '../support/fixtures.dart';

void main() {
  late InMemoryWardrobeRepository repository;
  late InMemoryEventLog log;
  late InMemoryOutfitRepository outfits;
  late ProviderContainer container;

  setUp(() async {
    repository = InMemoryWardrobeRepository();
    log = InMemoryEventLog();
    outfits = InMemoryOutfitRepository();
    container = ProviderContainer(
      overrides: [
        wardrobeRepositoryProvider.overrideWithValue(repository),
        eventLogProvider.overrideWithValue(log),
        outfitRepositoryProvider.overrideWithValue(outfits),
      ],
    );
    addTearDown(container.dispose);
    for (final id in ['tee', 'jeans']) {
      await repository.save(
        confidentItem(id: id, name: id, usage: const UsageStats.none()),
      );
    }
  });

  const ids = [ItemId('tee'), ItemId('jeans')];
  Future<WardrobeItem> item(String id) async =>
      (await repository.byId(ItemId(id)))!;
  UndoRecorder recorder() => container.read(undoRecorderProvider);

  test('an outfit worn by mistake goes back, uncounted', () async {
    final done = await recorder().track(
      ids,
      () => container.read(outfitControllerProvider).wearItems(ids),
    );
    expect((await item('tee')).usage.timesWorn, 1);
    expect((await item('tee')).lifecycle, LifecycleState.inLaundry);

    await recorder().undo(done);

    for (final id in ['tee', 'jeans']) {
      expect((await item(id)).lifecycle, LifecycleState.active);
      expect((await item(id)).usage.timesWorn, 0);
      expect((await item(id)).usage.lastWornAt, isNull);
    }
    // And the pair is not remembered as worn together.
    expect(await log.wears(), isEmpty);
  });

  test('a garment that has moved on stays put, but stops counting', () async {
    final done = await recorder().track(
      ids,
      () => container.read(outfitControllerProvider).wearItems(ids),
    );
    await container.read(laundryControllerProvider).move([
      ids.first,
    ], LifecycleState.beingWashed);

    await recorder().undo(done);

    expect((await item('tee')).lifecycle, LifecycleState.beingWashed);
    expect((await item('tee')).usage.timesWorn, 0);
    expect((await item('jeans')).lifecycle, LifecycleState.active);
  });

  test('a saved outfit gets its own count back, and keeps a rename', () async {
    final controller = container.read(outfitControllerProvider);
    final saved = await controller.saveItems(
      [await item('tee'), await item('jeans')],
      name: 'Sunday',
      occasion: Occasion.everyday,
    );
    final done = await recorder().track(
      saved.itemIds,
      () => controller.wear(saved),
      alsoUndo: () => controller.unwear(saved),
    );
    await controller.rename((await outfits.all()).single, 'Saturday');

    await recorder().undo(done);

    final now = (await outfits.all()).single;
    expect(now.usage.timesWorn, 0);
    expect(now.name, 'Saturday');
  });

  test('Worn today goes back to the list with the same picks', () async {
    container.listen(wornTodayControllerProvider, (_, _) {});
    final controller = container.read(wornTodayControllerProvider.notifier);
    await controller.ready;
    controller.toggle(ids.first);
    await controller.commit();
    expect(container.read(wornTodayControllerProvider).isDone, isTrue);

    await controller.undo();

    final state = container.read(wornTodayControllerProvider);
    expect(state.isDone, isFalse);
    expect(state.selected, {ids.first});
    expect((await item('tee')).usage.timesWorn, 0);
  });

  testWidgets('the button is offered, works, and leaves by itself', (
    tester,
  ) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => withUndo(
                  context,
                  ids: ids,
                  action: () => container
                      .read(laundryControllerProvider)
                      .move(ids, LifecycleState.inLaundry),
                  message: () => 'In the basket.',
                ),
                child: const Text('Go'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Undone.'), findsOneWidget);
    expect((await item('tee')).lifecycle, LifecycleState.active);

    await tester.tap(find.text('Go'));
    await tester.pumpAndSettle();
    await tester.pump(undoWindow);
    await tester.pumpAndSettle();
    expect(find.text('Undo'), findsNothing);
  });
}
