/// Outfits put on days that have not happened yet, and what stands in the way.
///
/// The plan is only ids on dates. Whether a garment is ready is worked out
/// against the wardrobe each time it is asked, because that is what changes: a
/// shirt planned on Sunday for Thursday is clean on Sunday and in the basket
/// by Tuesday, and the plan is the thing that should notice.
library;

import '../events/wear_calendar.dart';
import '../laundry/wears_before_wash.dart';
import '../shared/ids.dart';
import '../wardrobe/model/lifecycle.dart';
import '../wardrobe/model/wardrobe_item.dart';

final class PlannedOutfit {
  const PlannedOutfit({required this.itemIds, this.name});

  final List<ItemId> itemIds;

  /// The saved outfit's name, when it came from one.
  final String? name;

  Map<String, Object?> toJson() => {
        'items': [for (final id in itemIds) id.value],
        if (name != null) 'name': name,
      };
}

final class WeekPlan {
  const WeekPlan([this.days = const {}]);

  final Map<CalendarDate, PlannedOutfit> days;

  bool get isEmpty => days.isEmpty;

  PlannedOutfit? operator [](CalendarDate date) => days[date];

  WeekPlan withDay(CalendarDate date, PlannedOutfit outfit) =>
      WeekPlan({...days, date: outfit});

  WeekPlan without(CalendarDate date) => WeekPlan({
        for (final MapEntry(:key, :value) in days.entries)
          if (key != date) key: value,
      });

  /// The plan with the days before [today] dropped. What was worn is the
  /// calendar's to remember; a plan for yesterday is nothing.
  WeekPlan from(CalendarDate today) => WeekPlan({
        for (final MapEntry(:key, :value) in days.entries)
          if (!key.isBefore(today)) key: value,
      });

  Map<String, Object?> toJson() => {
        for (final MapEntry(:key, :value) in days.entries)
          '$key': value.toJson(),
      };

  /// Days that do not read are left out rather than losing the rest.
  static WeekPlan fromJson(Map<String, Object?> json) => WeekPlan({
        for (final MapEntry(:key, :value) in json.entries)
          if ((_date(key), value)
              case (final CalendarDate date, final Map<Object?, Object?> day))
            if (day['items'] case final List<Object?> items)
              date: PlannedOutfit(
                itemIds: [
                  for (final id in items)
                    if (id is String) ItemId(id),
                ],
                name: day['name'] is String ? day['name'] as String : null,
              ),
      });

  static CalendarDate? _date(String text) {
    final parts = [for (final p in text.split('-')) int.tryParse(p)];
    if (parts case [final int year, final int month, final int day]) {
      if (month < 1 || month > 12) return null;
      if (day < 1 || day > CalendarDate.daysIn(year, month)) return null;
      return CalendarDate(year, month, day);
    }
    return null;
  }
}

/// Why a planned garment is not ready.
enum PlanProblem {
  /// In the basket, and has to be washed before the day.
  needsWash,

  /// In the machine or on the line already: only has to be finished.
  inTheWash,

  /// Planned for an earlier day too, and will be dirty after it.
  wornBefore,

  packedAway,
  beingMended,

  /// Sold, given away or deleted since it was planned.
  gone,
}

final class PlanWarning {
  const PlanWarning({
    required this.date,
    required this.itemId,
    required this.problem,
    required this.by,
    this.item,
  });

  /// The day it is planned for.
  final CalendarDate date;
  final ItemId itemId;

  /// Null when it is [PlanProblem.gone] without trace.
  final WardrobeItem? item;
  final PlanProblem problem;

  /// The last day to deal with it: the day before, so that it has a night to
  /// dry, or today when there is no day before left.
  final CalendarDate by;
}

/// Everything standing between [plan] and being worn, soonest day first.
///
/// [items] should hold every garment the plan names that still exists.
List<PlanWarning> planWarnings(
  WeekPlan plan, {
  required Iterable<WardrobeItem> items,
  required CalendarDate today,
}) {
  final byId = {for (final item in items) item.id: item};
  final dates = plan.days.keys.where((d) => !d.isBefore(today)).toList()
    ..sort();
  final warnings = <PlanWarning>[];
  final planned = <ItemId, int>{};

  for (final date in dates) {
    final before = date.plusDays(-1);
    final by = before.isBefore(today) ? today : before;
    for (final id in plan.days[date]!.itemIds) {
      final item = byId[id];
      final wears = planned.update(id, (n) => n + 1, ifAbsent: () => 1);
      final again = wears > 1;
      final problem = _problemWith(item) ??
          // Fresh from the wash, or with the wears it has left, whichever the
          // plan has not used up yet.
          (again && wears > (item!.wearsLeft ?? wears)
              ? PlanProblem.wornBefore
              : null);
      if (problem == null) continue;
      // A garment in the basket is one job however many days want it.
      if (again && problem != PlanProblem.wornBefore) continue;
      warnings.add(
        PlanWarning(
          date: date,
          itemId: id,
          item: item,
          problem: problem,
          by: by,
        ),
      );
    }
  }
  return warnings;
}

PlanProblem? _problemWith(WardrobeItem? item) => switch (item?.lifecycle) {
      LifecycleState.active || LifecycleState.purchased => null,
      LifecycleState.inLaundry => PlanProblem.needsWash,
      LifecycleState.beingWashed ||
      LifecycleState.beingDried =>
        PlanProblem.inTheWash,
      LifecycleState.stored => PlanProblem.packedAway,
      LifecycleState.beingRepaired => PlanProblem.beingMended,
      _ => PlanProblem.gone,
    };

/// Whether it goes in the wash each time it is worn, so nobody wears it twice
/// running. Jeans, coats and shoes are worn for days, and warning about those
/// would teach people to skip the warnings.
bool washedAfterEachWear(WardrobeItem item) => item.wearLimit == 1;
