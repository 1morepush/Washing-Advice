/// Where a garment goes once it has been worn, and writing down a day that was
/// missed.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/features/history/undo.dart';
import 'package:washing_advice/features/history/wear_log.dart';
import 'package:washing_advice/features/laundry/worn_today_controller.dart';
import 'package:washing_advice/features/sell/list/listing_clock.dart';

import '../support/fixtures.dart';

void main() {
  late InMemoryWardrobeRepository wardrobe;
  late InMemoryEventLog events;
  late ProviderContainer container;
  final now = DateTime(2026, 12, 27, 20);
  const today = CalendarDate(2026, 12, 27);
  final yesterday = today.plusDays(-1);

  setUp(() async {
    wardrobe = InMemoryWardrobeRepository();
    events = InMemoryEventLog();
    container = ProviderContainer(
      overrides: [
        wardrobeRepositoryProvider.overrideWithValue(wardrobe),
        eventLogProvider.overrideWithValue(events),
        listingClockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    await wardrobe.saveAll([
      confidentItem(id: 'tee', name: 'Tee'),
      confidentItem(id: 'jeans', name: 'Jeans', type: ItemType.jeans),
      confidentItem(id: 'shoes', name: 'Trainers', type: ItemType.sneakers),
    ]);
  });

  const tee = ItemId('tee'), jeans = ItemId('jeans'), shoes = ItemId('shoes');
  Future<LifecycleState> where(ItemId id) async =>
      (await wardrobe.byId(id))!.lifecycle;
  Future<int> wears(ItemId id) async =>
      (await wardrobe.byId(id))!.usage.timesWorn;
  WearLog log() => container.read(wearLogProvider);

  group('the wear log', () {
    test('a tee goes in the basket, jeans and shoes do not', () async {
      final done = await log().log([tee, jeans, shoes]);
      expect(done.basket, {tee});
      expect(done.kept, 2);
      expect(await where(tee), LifecycleState.inLaundry);
      expect(await where(jeans), LifecycleState.active);
      expect(await where(shoes), LifecycleState.active);
    });

    test('jeans go once they have been worn enough', () async {
      for (var day = 5; day > 0; day--) {
        await log().log([jeans], at: now.subtract(Duration(days: day)));
      }
      expect(await where(jeans), LifecycleState.active);
      expect((await log().log([jeans])).basket, {jeans});
    });

    test('what was said by hand wins', () async {
      final done = await log().log([tee, jeans], wash: {jeans}, keep: {tee});
      expect(done.basket, {jeans});
    });

    test('the same day is one wear, however often it is tapped', () async {
      await log().log([jeans]);
      final again = await log().log([jeans, shoes]);
      expect(again.already, {jeans});
      expect(again.logged, [shoes]);
      expect(await wears(jeans), 1);
    });

    test('an undone wear can be logged again', () async {
      final undo = container.read(undoRecorderProvider);
      await undo.undo(await undo.track([jeans], () => log().log([jeans])));
      expect(await wears(jeans), 0);
      expect((await log().log([jeans])).logged, [jeans]);
    });

    test('says what happened', () {
      expect(
        WearOutcome(logged: [tee], basket: {tee}).said,
        'Recorded as worn. It is in the basket.',
      );
      expect(
        WearOutcome(logged: [tee, jeans, shoes], basket: {tee}).said,
        'Recorded as worn. 1 in the basket, 2 good to wear again.',
      );
      expect(
        WearOutcome(already: {tee}).said,
        'Already recorded for that day.',
      );
    });
  });

  group('a day that was missed', () {
    late WornTodayController controller;

    Future<void> open() async {
      container.listen(wornTodayControllerProvider, (_, _) {});
      controller = container.read(wornTodayControllerProvider.notifier);
      await controller.ready;
    }

    WornTodayState state() => container.read(wornTodayControllerProvider);

    test('is written down on that day', () async {
      await open();
      await controller.setDay(yesterday);
      controller.toggle(jeans);
      await controller.commit();

      final worn = (await events.all()).whereType<ItemWorn>().single;
      expect(CalendarDate.of(worn.occurredAt), yesterday);
      expect((await wardrobe.byId(jeans))!.usage.lastWornAt!.day, 26);
    });

    test('offers what is in the wash by now, and leaves it there', () async {
      await wardrobe.save(
        (await wardrobe.byId(
          tee,
        ))!.copyWith(lifecycle: LifecycleState.beingDried),
      );
      await open();
      List<ItemId> offered() => [
        for (final candidate in state().candidates) candidate.item.id,
      ];
      expect(offered(), isNot(contains(tee)));

      await controller.setDay(yesterday);
      expect(offered(), contains(tee));
      controller.toggle(tee);
      expect(state().goesToBasket(state().picked.single), isFalse);
      await controller.commit();
      expect(await where(tee), LifecycleState.beingDried);
      expect(await wears(tee), 1);
    });

    test('does not offer what is down for it already', () async {
      await log().log([jeans], at: now.subtract(const Duration(days: 1)));
      await open();
      await controller.setDay(yesterday);
      expect([for (final item in state().already) item.id], [jeans]);
      expect(
        state().candidates.map((candidate) => candidate.item.id),
        isNot(contains(jeans)),
      );
    });

    test('a wear before the last wash dirties nothing today', () async {
      await container
          .read(wardrobeRecorderProvider)
          .record(
            ItemWashed(
              id: const EventId('w'),
              itemId: tee,
              occurredAt: now.subtract(const Duration(hours: 2)),
              recordedAt: now,
              record: LaundryRecord(washedAt: now),
            ),
          );
      await open();
      await controller.setDay(yesterday);
      controller.toggle(tee);
      expect(state().goesToBasket(state().picked.single), isFalse);
      await controller.commit();
      expect(await where(tee), LifecycleState.active);
    });

    test('a garment can be sent the other way before logging', () async {
      await open();
      controller
        ..toggle(tee)
        ..toggle(jeans);
      expect(state().picked.where(state().goesToBasket).map((i) => i.id), [
        tee,
      ]);
      controller
        ..changePlace(tee)
        ..changePlace(jeans);
      await controller.commit();
      expect(await where(tee), LifecycleState.active);
      expect(await where(jeans), LifecycleState.inLaundry);

      await controller.undo();
      expect(await where(jeans), LifecycleState.active);
      expect(state().selected, {tee, jeans});
      expect(await wears(tee), 0);
    });
  });
}
