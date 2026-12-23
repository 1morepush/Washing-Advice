/// What each garment has actually been worn for.
///
/// The occasion tables in `model/occasion.dart` are a default: they say a
/// hoodie is not work wear, which is true of most offices and wrong about
/// yours. A tag has always been able to say so, but nobody tags forty garments.
/// The wear log already knows, because a wear can carry its occasion, so this
/// reads it back.
///
/// It only ever learns that a garment *is* worn for something. Not having been
/// worn to work is not evidence that it does not belong there, since most wears
/// are logged without saying what they were for, so nothing here takes a
/// garment away from an occasion its type suits.
library;

import '../events/wardrobe_event.dart';
import '../events/wear_calendar.dart';
import '../shared/ids.dart';
import 'model/occasion.dart';

DateTime _deviceLocal(DateTime instant) => instant.toLocal();

/// How many separate days make it a habit rather than a one-off.
///
/// One is not enough: the day the smart trousers were all in the wash should
/// not put joggers on the work list for good. The same bar as the co-wear
/// graph sets for calling two garments a pair.
const int learnedAfterDays = 2;

/// How often each garment was worn for each occasion, in days.
final class OccasionHistory {
  const OccasionHistory._(this._days);

  /// Nothing learned yet, the state of every new wardrobe.
  const OccasionHistory.empty() : _days = const {};

  /// Folds the wears that say what they were for.
  ///
  /// Counted in days and not in wears, so tapping twice is not a habit. A wear
  /// with no occasion, or one a later version of the app invented, is skipped.
  /// Pass wears that still count (`EventLog.wears`): this does not look for
  /// undone ones.
  factory OccasionHistory.fromWears(
    Iterable<ItemWorn> wears, {
    LocalClock toLocal = _deviceLocal,
  }) {
    final byName = Occasion.values.asNameMap();
    final dates = <ItemId, Map<Occasion, Set<CalendarDate>>>{};
    for (final wear in wears) {
      final occasion = byName[wear.occasion];
      if (occasion == null) continue;
      dates
          .putIfAbsent(wear.itemId, () => {})
          .putIfAbsent(occasion, () => {})
          .add(CalendarDate.of(toLocal(wear.occurredAt)));
    }
    return OccasionHistory._({
      for (final MapEntry(key: id, value: byOccasion) in dates.entries)
        id: {
          for (final MapEntry(key: occasion, value: days) in byOccasion.entries)
            occasion: days.length,
        },
    });
  }

  final Map<ItemId, Map<Occasion, int>> _days;

  bool get isEmpty => _days.isEmpty;

  /// On how many days [id] was worn for [occasion].
  int daysWorn(ItemId id, Occasion occasion) => _days[id]?[occasion] ?? 0;

  /// Whether [id] has been worn for [occasion] often enough to count on.
  bool hasLearned(ItemId id, Occasion occasion) =>
      daysWorn(id, occasion) >= learnedAfterDays;

  /// Every occasion learned for [id], in the order [Occasion] lists them.
  List<Occasion> learnedFor(ItemId id) => [
        for (final occasion in Occasion.values)
          if (hasLearned(id, occasion)) occasion,
      ];
}
