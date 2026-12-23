/// A year of getting dressed, in a handful of facts.
///
/// Folded from the wear log like the calendar is, so it covers years that were
/// over before the feature existed. Each fact is absent when the log cannot
/// support it: a year with one logged day has no favourite, and saying it does
/// would be the sort of thing that makes people stop believing the rest.
library;

import '../shared/ids.dart';
import '../wardrobe/color_family.dart';
import '../wardrobe/model/item_attributes.dart';
import '../wardrobe/model/item_color.dart';
import '../wardrobe/model/wardrobe_item.dart';
import 'wardrobe_event.dart';
import 'wear_calendar.dart';

/// A garment and how often it was worn in the year.
typedef YearWears = ({WardrobeItem item, int wears});

/// A colour, and its share of the year's wears, `0..1`.
typedef YearColor = ({ColorFamily family, double share});

final class YearReview {
  const YearReview({
    required this.year,
    required this.wears,
    required this.daysLogged,
    required this.garmentsWorn,
    required this.topWorn,
    required this.forgotten,
    this.bestValue,
    this.favoriteColor,
    this.busiestMonth,
  });

  final int year;

  /// Garments put on, counting each once a day however often it was tapped.
  final int wears;
  final int daysLogged;
  final int garmentsWorn;

  /// Worn on more than one day, most first. At most five.
  final List<YearWears> topWorn;

  /// The lowest cost per wear, over its whole life, of what was worn this
  /// year. Null when nothing worn has a price.
  final WardrobeItem? bestValue;

  final YearColor? favoriteColor;

  /// 1 to 12, or null when no month stands out.
  final int? busiestMonth;

  /// Owned for long enough to have been worn, and not worn all year.
  final List<WardrobeItem> forgotten;

  bool get isEmpty => wears == 0;

  WardrobeItem? get mostWorn => topWorn.isEmpty ? null : topWorn.first.item;
}

/// How long a garment has to have been in the wardrobe before leaving it there
/// counts as forgetting it.
const _settledAfter = Duration(days: 60);

/// The years [wears] fall in, newest first.
List<int> yearsWorn(
  Iterable<ItemWorn> wears, {
  LocalClock toLocal = _deviceLocal,
}) =>
    {for (final wear in wears) toLocal(wear.occurredAt).year}.toList()
      ..sort((x, y) => y.compareTo(x));

DateTime _deviceLocal(DateTime instant) => instant.toLocal();

/// Looks back over [year].
///
/// [items] is everything the wears name, sold and given away included, because
/// those were worn too; only what is still owned can be forgotten.
YearReview reviewYear(
  int year, {
  required Iterable<ItemWorn> wears,
  required Iterable<WardrobeItem> items,
  required DateTime now,
  LocalClock toLocal = _deviceLocal,
}) {
  final byId = {for (final item in items) item.id: item};

  final days = <CalendarDate, Set<ItemId>>{};
  for (final wear in wears) {
    final local = toLocal(wear.occurredAt);
    if (local.year != year) continue;
    (days[CalendarDate.of(local)] ??= {}).add(wear.itemId);
  }

  final counts = <ItemId, int>{};
  final months = <int, int>{};
  final colors = <ColorFamily, int>{};
  var colored = 0;
  for (final MapEntry(key: day, value: ids) in days.entries) {
    months[day.month] = (months[day.month] ?? 0) + 1;
    for (final id in ids) {
      counts[id] = (counts[id] ?? 0) + 1;
      if (byId[id]?.colors.value.dominant case final ItemColor color) {
        final family = ColorFamily.of(color);
        colors[family] = (colors[family] ?? 0) + 1;
        colored++;
      }
    }
  }

  final ranked = [
    for (final MapEntry(key: id, value: count) in counts.entries)
      if (byId[id] case final WardrobeItem item) (item: item, wears: count),
  ]..sort((x, y) {
      final byCount = y.wears.compareTo(x.wears);
      return byCount != 0
          ? byCount
          : x.item.displayName.compareTo(y.item.displayName);
    });

  WardrobeItem? bestValue;
  for (final (:item, wears: _) in ranked) {
    final cost = item.costPerWear;
    if (cost == null) continue;
    if (bestValue == null || cost < bestValue.costPerWear!) bestValue = item;
  }

  final favorite = _clearWinner(colors);
  // A year still running is judged from today, a finished one from its end.
  final end = DateTime(year + 1);
  final asOf = toLocal(now).isBefore(end) ? toLocal(now) : end;

  return YearReview(
    year: year,
    wears: counts.values.fold(0, (sum, n) => sum + n),
    daysLogged: days.length,
    garmentsWorn: counts.length,
    topWorn: [
      for (final entry in ranked)
        if (entry.wears > 1) entry,
    ].take(5).toList(),
    bestValue: bestValue,
    favoriteColor: favorite == null
        ? null
        : (family: favorite, share: colors[favorite]! / colored),
    busiestMonth: months.length < 2 ? null : _clearWinner(months),
    forgotten: [
      for (final item in byId.values)
        if (item.lifecycle.isOwned &&
            _isDressing(item) &&
            !counts.containsKey(item.id) &&
            asOf.difference(toLocal(item.addedAt)) >= _settledAfter)
          item,
    ]..sort((x, y) => x.addedAt.compareTo(y.addedAt)),
  );
}

/// The key counted most, or null when two tie for it.
T? _clearWinner<T>(Map<T, int> counts) {
  T? best;
  var most = 0;
  var tied = false;
  for (final MapEntry(:key, :value) in counts.entries) {
    if (value > most) {
      best = key;
      most = value;
      tied = false;
    } else if (value == most) {
      tied = true;
    }
  }
  return tied ? null : best;
}

/// Clothes somebody chooses to wear. Towels are not forgotten, and nobody logs
/// which underwear it was.
bool _isDressing(WardrobeItem item) => switch (item.category) {
      ItemCategory.household ||
      ItemCategory.underwear ||
      ItemCategory.legwear ||
      ItemCategory.sleepwear ||
      ItemCategory.swimwear =>
        false,
      _ => true,
    };
