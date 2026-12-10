/// Which days are good for drying washing outside.
///
/// A load washed on a wet, still, cold day dries on a rack indoors for a day
/// and a half; the same load on a dry, breezy, mild day is dry on the line by
/// the afternoon. So "when should I wash?" is mostly a question about the
/// weather in the days ahead, and this answers it from the same forecast the
/// outfit suggestions use.
///
/// Like `outfits/weather.dart`, every judgement is a named threshold below, so
/// the screen can say *why* a day is good and a reader can disagree with a
/// number. It knows nothing about the wardrobe: a day that is good for drying
/// is good for everything on the line, and what must not go on a line at all
/// is the care label's business, not the weather's.
library;

import '../outfits/weather.dart';

/// How a day suits drying washing outside.
///
/// Declared best first, so [index] orders them.
enum DryingOutlook {
  good('Good drying'),
  fair('Fair drying'),
  poor('Dry indoors');

  const DryingOutlook(this.label);

  final String label;
}

/// A day's outlook and the reasons for it, plain enough to show.
final class DryingVerdict {
  const DryingVerdict(this.outlook, this.reasons);

  final DryingOutlook outlook;

  /// Short phrases, most important first: `dry`, `mild`, `a breeze`. No
  /// numbers: the screen shows the day's temperature in the person's own unit
  /// beside them.
  final List<String> reasons;
}

/// Thresholds, in one place.
abstract final class DryingThresholds {
  /// A rain chance at or above this means the washing may well get rained on.
  static const double rainLikelyPercent = 40;

  /// Below this the day is as dry as forecasts promise.
  static const double dryPercent = 20;

  /// Rain at or above this, in the day's total, wets a line.
  static const double wettingMm = 1;

  /// A feels-like high below this dries almost nothing outside.
  static const double tooColdC = 5;

  /// A feels-like high at or above this dries a load in an afternoon.
  static const double mildC = 14;

  /// A breeze from this speed carries moisture away.
  static const double breezeKph = 8;

  /// Gusts above this blow pegs off and wash onto the ground.
  static const double tooWindyKph = 45;
}

/// How [day] suits drying washing outside.
///
/// * **Poor** when it is likely to rain (by the sky, the chance or the total),
///   when the warmest it gets is too cold to dry anything, or when it is gale
///   windy.
/// * **Good** when it is dry, mild and has a breeze.
/// * **Fair** otherwise: dry, but cool or still, so it dries slowly.
///
/// Missing numbers are not held against a day; the sky alone then decides
/// whether it is wet.
DryingVerdict dryingOutlook(Weather day) {
  final chance = day.rainChancePercent;
  final mm = day.rainMm;
  final wind = day.windKph;
  final high = day.feelsLikeHighC;

  final wet = day.condition.isWet ||
      (chance != null && chance >= DryingThresholds.rainLikelyPercent) ||
      (mm != null && mm >= DryingThresholds.wettingMm);
  if (wet) {
    return const DryingVerdict(DryingOutlook.poor, ['rain likely']);
  }
  if (high < DryingThresholds.tooColdC) {
    return const DryingVerdict(DryingOutlook.poor, ['too cold']);
  }
  if (wind != null && wind > DryingThresholds.tooWindyKph) {
    return const DryingVerdict(DryingOutlook.poor, ['too windy']);
  }

  final reallyDry = chance == null || chance < DryingThresholds.dryPercent;
  final mild = high >= DryingThresholds.mildC;
  final breezy = wind != null && wind >= DryingThresholds.breezeKph;

  final reasons = [
    reallyDry ? 'dry' : 'mostly dry',
    if (mild) 'mild' else 'cool',
    if (breezy) 'a breeze' else if (wind != null) 'little wind',
  ];
  final good = reallyDry && mild && breezy;
  return DryingVerdict(good ? DryingOutlook.good : DryingOutlook.fair, reasons);
}

/// The index in [days] of the best one to dry washing outside, or null when
/// none is better than drying indoors.
///
/// The best outlook wins. Between days with the same outlook the earlier one
/// wins: washing done sooner is washing that is not waiting in the basket, and
/// the forecast is surer the nearer the day is.
int? bestDryingDay(List<Weather> days) {
  int? best;
  DryingOutlook? bestOutlook;
  for (final (index, day) in days.indexed) {
    final outlook = dryingOutlook(day).outlook;
    if (outlook == DryingOutlook.poor) continue;
    if (bestOutlook == null || outlook.index < bestOutlook.index) {
      best = index;
      bestOutlook = outlook;
    }
  }
  return best;
}
