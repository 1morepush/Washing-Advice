import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  WearObservation saw(
    WearType type, {
    WearSeverity severity = WearSeverity.moderate,
    int daysAgo = 0,
  }) =>
      WearObservation(
        type: type,
        severity: severity,
        observedAt: testNow.subtract(Duration(days: daysAgo)),
      );

  WardrobeItem worn(
    String id,
    List<WearObservation> seen, {
    ItemType type = ItemType.tShirt,
    LifecycleState lifecycle = LifecycleState.active,
  }) =>
      buildItem(
        id: id,
        type: type,
        lifecycle: lifecycle,
        condition: ConditionAssessment(seen),
      );

  test('worst first, then the one waiting longest', () {
    final jobs = repairsIn([
      worn('new', [saw(WearType.looseSeam)]),
      worn('old', [saw(WearType.brokenFastener, daysAgo: 30)]),
      worn('bad', [saw(WearType.tear, severity: WearSeverity.severe)]),
    ]);
    expect(jobs.map((j) => j.item.id.value), ['bad', 'old', 'new']);
    expect(jobs.first.suggestsTailor, isTrue);
    expect(jobs.last.suggestsTailor, isFalse);
  });

  test('what a needle cannot fix is not a repair', () {
    expect(
      repairsIn([
        worn('x', [
          saw(WearType.fading),
          saw(WearType.stain),
          saw(WearType.shrunk),
          saw(WearType.stretchedOut),
          saw(WearType.odour),
        ]),
      ]),
      isEmpty,
    );
  });

  test('one garment can need two things', () {
    expect(
      repairsIn([
        worn('x', [saw(WearType.hole), saw(WearType.brokenFastener)]),
      ]),
      hasLength(2),
    );
  });

  test('something sold is not waiting to be mended', () {
    expect(
      repairsIn([
        worn('x', [saw(WearType.hole)], lifecycle: LifecycleState.sold),
      ]),
      isEmpty,
    );
  });

  test('a hole in knitting is darned, in cloth it is patched', () {
    String job(ItemType type) => repairsIn([
          worn('x', [saw(WearType.hole)], type: type),
        ]).single.guide.job;
    expect(job(ItemType.sweater), 'Darn the hole');
    expect(job(ItemType.jeans), 'Patch the hole');
  });

  test('mending takes off every report of that kind, and no other', () {
    final condition = ConditionAssessment([
      saw(WearType.looseSeam, daysAgo: 9),
      saw(WearType.looseSeam),
      saw(WearType.fading),
    ]);
    expect(condition.warrantsGentlerCare, isTrue);
    final mended = condition.mended(WearType.looseSeam);
    expect(mended.current.keys, [WearType.fading]);
  });
}
