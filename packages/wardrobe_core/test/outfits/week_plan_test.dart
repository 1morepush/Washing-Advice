import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  const monday = CalendarDate(2026, 12, 21);
  final thursday = monday.plusDays(3);

  PlannedOutfit wearing(List<String> ids) =>
      PlannedOutfit(itemIds: [for (final id in ids) ItemId(id)]);

  List<PlanWarning> warnings(WeekPlan plan, List<WardrobeItem> items) =>
      planWarnings(plan, items: items, today: monday);

  test('a dirty shirt has to be washed by the day before', () {
    final found = warnings(
      const WeekPlan().withDay(thursday, wearing(['shirt', 'jeans'])),
      [
        buildItem(id: 'shirt', lifecycle: LifecycleState.inLaundry),
        buildItem(id: 'jeans', type: ItemType.jeans),
      ],
    );
    expect(found.single.itemId.value, 'shirt');
    expect(found.single.problem, PlanProblem.needsWash);
    expect(found.single.by, monday.plusDays(2));
  });

  test('for today, by is today', () {
    final found = warnings(
      const WeekPlan().withDay(monday, wearing(['shirt'])),
      [buildItem(id: 'shirt', lifecycle: LifecycleState.inLaundry)],
    );
    expect(found.single.by, monday);
  });

  test('each reason a garment is not ready', () {
    PlanProblem problem(LifecycleState state) => warnings(
          const WeekPlan().withDay(thursday, wearing(['x'])),
          [buildItem(id: 'x', lifecycle: state)],
        ).single.problem;

    expect(problem(LifecycleState.beingDried), PlanProblem.inTheWash);
    expect(problem(LifecycleState.stored), PlanProblem.packedAway);
    expect(problem(LifecycleState.beingRepaired), PlanProblem.beingMended);
    expect(problem(LifecycleState.sold), PlanProblem.gone);
    expect(
      warnings(const WeekPlan().withDay(thursday, wearing(['x'])), [])
          .single
          .problem,
      PlanProblem.gone,
    );
  });

  test('a shirt planned twice needs a wash between, jeans do not', () {
    final found = warnings(
      const WeekPlan()
          .withDay(monday, wearing(['shirt', 'jeans']))
          .withDay(thursday, wearing(['shirt', 'jeans'])),
      [
        buildItem(id: 'shirt'),
        buildItem(id: 'jeans', type: ItemType.jeans),
      ],
    );
    expect(found.single.itemId.value, 'shirt');
    expect(found.single.problem, PlanProblem.wornBefore);
    expect(found.single.date, thursday);
  });

  test('one garment in the basket is one job, however many days', () {
    final found = warnings(
      const WeekPlan()
          .withDay(monday, wearing(['jeans']))
          .withDay(thursday, wearing(['jeans'])),
      [
        buildItem(
          id: 'jeans',
          type: ItemType.jeans,
          lifecycle: LifecycleState.inLaundry,
        ),
      ],
    );
    expect(found, hasLength(1));
  });

  test('days gone by are dropped', () {
    final plan = const WeekPlan()
        .withDay(monday.plusDays(-1), wearing(['a']))
        .withDay(monday, wearing(['b']));
    expect(plan.from(monday).days.keys, [monday]);
    expect(plan.without(monday).days.keys, [monday.plusDays(-1)]);
  });

  test('survives being stored, and one bad day does not lose the rest', () {
    final plan = const WeekPlan().withDay(
      thursday,
      const PlannedOutfit(itemIds: [ItemId('a')], name: 'Office'),
    );
    final read = WeekPlan.fromJson({
      ...plan.toJson(),
      '2026-02-30': {
        'items': ['z'],
      },
      'soon': 3,
    });
    expect(read.days.keys, [thursday]);
    expect(read[thursday]!.name, 'Office');
    expect(read[thursday]!.itemIds, const [ItemId('a')]);
  });

  test('days cross a year end', () {
    expect(
      const CalendarDate(2026, 12, 30).plusDays(3),
      const CalendarDate(2027, 1, 2),
    );
  });

  test('jeans on their last wear before a wash cannot be planned twice', () {
    final found = warnings(
      const WeekPlan()
          .withDay(monday, wearing(['jeans']))
          .withDay(thursday, wearing(['jeans'])),
      [
        buildItem(
          id: 'jeans',
          type: ItemType.jeans,
          usage: const UsageStats(timesWorn: 5, wearsSinceWash: 5),
        ),
      ],
    );
    expect(found.single.problem, PlanProblem.wornBefore);
    expect(found.single.date, thursday);
  });
}
