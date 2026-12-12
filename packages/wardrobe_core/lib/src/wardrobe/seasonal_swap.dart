/// Packing away what the season does not need, and bringing back what it does.
///
/// A garment packed away is [LifecycleState.stored]: still owned, out of the
/// outfit ideas and the everyday wardrobe. This decides two things from what
/// the wardrobe knows, so the app can offer a swap rather than make one:
///
/// * whether a garment is for **warm** weather, **cold** weather, or any
///   ([seasonLeanOf]); and
/// * whether the days ahead call for a swap at all ([swapSeasonFor]), and if
///   so which garments to pack away and which to bring back ([planSwap]).
///
/// The seasons a garment was given win over its type: somebody who says their
/// linen shirt is for all seasons is not overruled by "linen". With no seasons
/// recorded, only types that are plainly one or the other lean at all — shorts
/// and sandals warm, coats and heavy knits cold. Everything else stays where
/// it is, because packing away the wrong jumper is worse than leaving one out.
library;

import 'model/item_attributes.dart';
import 'model/lifecycle.dart';
import 'model/wardrobe_item.dart';

/// Which weather a garment is for.
enum SeasonLean { warm, cold, any }

/// The two directions a swap goes in.
enum SwapSeason {
  /// Getting warmer: pack away the cold-weather things, bring back the warm.
  warm('Warmer weather'),

  /// Getting colder: pack away the warm-weather things, bring back the cold.
  cold('Colder weather');

  const SwapSeason(this.label);

  final String label;

  /// The lean that is wanted out of storage in this season.
  SeasonLean get wanted => this == warm ? SeasonLean.warm : SeasonLean.cold;

  /// The lean that is packed away in this season.
  SeasonLean get unwanted => this == warm ? SeasonLean.cold : SeasonLean.warm;
}

/// Thresholds, in one place.
abstract final class SwapThresholds {
  /// An average feels-like high below this, over the days ahead, is a cold
  /// spell worth unpacking the winter things for.
  static const double coldBelowC = 12;

  /// At or above this it is warm enough for the summer things.
  static const double warmFromC = 18;

  /// Fewer forecast days than this say nothing about a season.
  static const int minimumDays = 3;
}

const Set<ItemType> _warmTypes = {
  ItemType.shorts,
  ItemType.sandals,
  ItemType.tankTop,
  ItemType.swimwear,
};

const Set<ItemType> _coldTypes = {
  ItemType.coat,
  ItemType.sweater,
  ItemType.gloves,
  ItemType.scarf,
  ItemType.boots,
};

/// Which weather [item] is for.
SeasonLean seasonLeanOf(WardrobeItem item) {
  final seasons = item.seasons;
  if (seasons.isNotEmpty) {
    if (seasons.contains(Season.allSeason)) return SeasonLean.any;
    final warm = seasons.every((s) => s == Season.spring || s == Season.summer);
    final cold = seasons.every((s) => s == Season.autumn || s == Season.winter);
    if (warm && seasons.contains(Season.summer)) return SeasonLean.warm;
    if (cold && seasons.contains(Season.winter)) return SeasonLean.cold;
    return SeasonLean.any;
  }
  final type = item.type.value;
  if (_warmTypes.contains(type)) return SeasonLean.warm;
  if (_coldTypes.contains(type)) return SeasonLean.cold;
  return SeasonLean.any;
}

/// Whether the days ahead call for a swap, from their feels-like highs in
/// Celsius: colder when their average is below [SwapThresholds.coldBelowC],
/// warmer from [SwapThresholds.warmFromC], and nothing in between or with too
/// few days to go on.
SwapSeason? swapSeasonFor(List<double> feelsLikeHighsC) {
  if (feelsLikeHighsC.length < SwapThresholds.minimumDays) return null;
  final average =
      feelsLikeHighsC.reduce((a, b) => a + b) / feelsLikeHighsC.length;
  if (average < SwapThresholds.coldBelowC) return SwapSeason.cold;
  if (average >= SwapThresholds.warmFromC) return SwapSeason.warm;
  return null;
}

/// What a swap into [season] would move.
final class SwapPlan {
  const SwapPlan({required this.packAway, required this.bringBack});

  /// In the wardrobe, and for the other season.
  final List<WardrobeItem> packAway;

  /// Packed away, and for this one.
  final List<WardrobeItem> bringBack;

  bool get isEmpty => packAway.isEmpty && bringBack.isEmpty;
}

/// The swap into [season] for [items]: what is out and wrong for it, and what
/// is packed away and right for it. Only garments that can be worn are packed
/// away: one in the wash or away for repair is not in the wardrobe to be put
/// away.
SwapPlan planSwap(List<WardrobeItem> items, SwapSeason season) => SwapPlan(
      packAway: [
        for (final item in items)
          if (item.lifecycle == LifecycleState.active &&
              seasonLeanOf(item) == season.unwanted)
            item,
      ],
      bringBack: [
        for (final item in items)
          if (item.lifecycle == LifecycleState.stored &&
              seasonLeanOf(item) == season.wanted)
            item,
      ],
    );
