import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  final tee = buildItem(id: 'tee', careInstructions: cottonCare);
  final jeans = buildItem(
    id: 'jeans',
    type: ItemType.jeans,
    careInstructions: heavyCare,
  );
  final jumper = buildItem(
    id: 'jumper',
    type: ItemType.sweater,
    composition: const {Fiber.wool: 100},
    careInstructions: delicateCare,
  );
  final running = buildItem(
    id: 'running',
    type: ItemType.activewearTop,
    composition: const {Fiber.polyester: 100},
    careInstructions: cottonCare,
  );

  group('outsideHours', () {
    test('by what it is made of and how thick it is', () {
      expect(outsideHours(running), DryingHours.quick);
      expect(outsideHours(tee), DryingHours.everyday);
      expect(outsideHours(jeans), DryingHours.heavy);
      expect(outsideHours(jumper), DryingHours.wool);
    });
  });

  group('dryingHours', () {
    test('outside depends on the day', () {
      expect(
        dryingHours(tee, DryingPlace.outside, outlook: DryingOutlook.good),
        4,
      );
      expect(
        dryingHours(tee, DryingPlace.outside, outlook: DryingOutlook.fair),
        6,
      );
      expect(
        dryingHours(tee, DryingPlace.outside, outlook: DryingOutlook.poor),
        isNull,
      );
      expect(dryingHours(tee, DryingPlace.outside), isNull);
    });

    test('indoors takes longer', () {
      expect(dryingHours(tee, DryingPlace.indoors), 10);
    });

    test('the dryer only for what its label allows', () {
      expect(dryingHours(tee, DryingPlace.dryer), DryingHours.dryer);
      expect(dryingHours(jeans, DryingPlace.dryer), DryingHours.dryerHeavy);
      expect(dryingHours(jumper, DryingPlace.dryer), isNull);
    });
  });

  group('estimateDrying', () {
    final hungAt = DateTime(2026, 12, 12, 10);

    test('done when the slowest garment is', () {
      final estimate = estimateDrying(
        [tee, jeans, running],
        DryingPlace.outside,
        startedAt: (_) => hungAt,
        outlook: DryingOutlook.good,
      );
      expect(estimate.doneAt, DateTime(2026, 12, 12, 16));
      expect(estimate.slowest, jeans);
      expect(estimate.unsuitable, isEmpty);
    });

    test('names what cannot go in the dryer', () {
      final estimate = estimateDrying(
        [tee, jumper],
        DryingPlace.dryer,
        startedAt: (_) => hungAt,
      );
      expect(estimate.doneAt, DateTime(2026, 12, 12, 11));
      expect(estimate.unsuitable, [jumper]);
    });

    test('counts each garment from when it was hung up', () {
      final estimate = estimateDrying(
        [tee, running],
        DryingPlace.outside,
        startedAt: (item) =>
            item == running ? hungAt.add(const Duration(hours: 3)) : hungAt,
        outlook: DryingOutlook.good,
      );
      // The tee at 14:00; the running top, hung at 13:00, at 15:00.
      expect(estimate.doneAt, DateTime(2026, 12, 12, 15));
      expect(estimate.slowest, running);
    });

    test('nowhere to dry is no time at all', () {
      final estimate = estimateDrying(
        [jumper],
        DryingPlace.dryer,
        startedAt: (_) => hungAt,
      );
      expect(estimate.doneAt, isNull);
      expect(estimate.slowest, isNull);
    });
  });
}
