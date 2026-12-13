/// How long washing takes to dry, and so when it will be done.
///
/// An estimate, said as one: the same jeans dry in four hours on a breezy line
/// and in a day on a radiator. The numbers below are typical times for a
/// spun load on a line on a good drying day, by what the garment is made of;
/// still or damp weather stretches them, indoors stretches them more, and a
/// dryer shortens them for whatever its care label lets go in one. Every
/// figure is named so it can be argued with.
library;

import '../care/model/care_symbols.dart';
import '../wardrobe/model/fabric.dart';
import '../wardrobe/model/item_attributes.dart';
import '../wardrobe/model/wardrobe_item.dart';
import 'drying_weather.dart';

/// Where washing dries.
enum DryingPlace {
  outside('On the line outside'),
  indoors('Indoors on a rack'),
  dryer('In the dryer');

  const DryingPlace(this.label);

  final String label;
}

/// Typical times, in hours.
abstract final class DryingHours {
  /// Polyester, nylon, silk and the other thin, smooth fibres.
  static const double quick = 2;

  /// Linen, hemp and ramie.
  static const double linen = 3;

  /// Cotton, and anything not known.
  static const double everyday = 4;

  /// Denim, sweatshirts, towels and coats: thick weaves that hold water.
  static const double heavy = 6;

  /// Wool and cashmere, which dry flat and slowly.
  static const double wool = 6;

  /// Down, which needs to dry right through or it smells.
  static const double down = 8;

  /// How much longer a fair drying day takes than a good one.
  static const double fairFactor = 1.5;

  /// How much longer indoors takes than a good day outside.
  static const double indoorsFactor = 2.5;

  /// A dryer cycle for an everyday load, and for a heavy one.
  static const double dryer = 1;
  static const double dryerHeavy = 1.5;
}

const Set<Fiber> _quickFibres = {
  Fiber.polyester,
  Fiber.nylon,
  Fiber.acrylic,
  Fiber.elastane,
  Fiber.silk,
  Fiber.viscose,
  Fiber.modal,
  Fiber.lyocell,
  Fiber.acetate,
};

const Set<ItemType> _heavyTypes = {
  ItemType.jeans,
  ItemType.hoodie,
  ItemType.sweatshirt,
  ItemType.coat,
  ItemType.jacket,
  ItemType.handTowel,
  ItemType.robe,
};

/// Hours for [item] on a line outside on a good drying day.
double outsideHours(WardrobeItem item) {
  final fibre = item.composition.value.dominantFiber;
  if (fibre == Fiber.down) return DryingHours.down;
  if (fibre == Fiber.wool || fibre == Fiber.cashmere) return DryingHours.wool;
  if (_heavyTypes.contains(item.type.value) ||
      item.composition.value.fabricClass == FabricClass.heavy) {
    return DryingHours.heavy;
  }
  if (fibre == Fiber.linen || fibre == Fiber.hemp || fibre == Fiber.ramie) {
    return DryingHours.linen;
  }
  if (fibre != null && _quickFibres.contains(fibre)) return DryingHours.quick;
  return DryingHours.everyday;
}

/// Hours for [item] at [place], with today's [outlook] for outside; null when
/// it should not go there: outside on a day for drying indoors, or in a dryer
/// its care label forbids.
double? dryingHours(
  WardrobeItem item,
  DryingPlace place, {
  DryingOutlook? outlook,
}) {
  final base = outsideHours(item);
  switch (place) {
    case DryingPlace.outside:
      return switch (outlook) {
        null || DryingOutlook.poor => null,
        DryingOutlook.good => base,
        DryingOutlook.fair => base * DryingHours.fairFactor,
      };
    case DryingPlace.indoors:
      return base * DryingHours.indoorsFactor;
    case DryingPlace.dryer:
      final DryCare dry = item.care.instructions.dry;
      if (!dry.tumbleDryAllowed) return null;
      return base >= DryingHours.heavy
          ? DryingHours.dryerHeavy
          : DryingHours.dryer;
  }
}

/// When a load hung up at its garments' start times will be dry at [place].
final class DryingEstimate {
  const DryingEstimate({
    required this.place,
    required this.doneAt,
    required this.slowest,
    required this.unsuitable,
  });

  final DryingPlace place;

  /// When the last garment should be dry; null when none can dry here.
  final DateTime? doneAt;

  /// The garment that decides [doneAt].
  final WardrobeItem? slowest;

  /// Garments that should not dry here: for a dryer, those whose labels say
  /// no; outside, all of them on a day for drying indoors.
  final List<WardrobeItem> unsuitable;
}

/// When [items] will be dry at [place], each counted from [startedAt] (when
/// it was hung up), with today's [outlook] for outside.
DryingEstimate estimateDrying(
  List<WardrobeItem> items,
  DryingPlace place, {
  required DateTime Function(WardrobeItem item) startedAt,
  DryingOutlook? outlook,
}) {
  DateTime? doneAt;
  WardrobeItem? slowest;
  final unsuitable = <WardrobeItem>[];
  for (final item in items) {
    final hours = dryingHours(item, place, outlook: outlook);
    if (hours == null) {
      unsuitable.add(item);
      continue;
    }
    final done = startedAt(item).add(
      Duration(minutes: (hours * 60).round()),
    );
    if (doneAt == null || done.isAfter(doneAt)) {
      doneAt = done;
      slowest = item;
    }
  }
  return DryingEstimate(
    place: place,
    doneAt: doneAt,
    slowest: slowest,
    unsuitable: unsuitable,
  );
}
