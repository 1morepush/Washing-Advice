/// "Should I buy this?", answered from what is already owned.
///
/// Three questions a shop cannot answer and a wardrobe can: is there already
/// one like it, what would it be worn with, and what will it be like to wash.
/// Nothing here is a model's opinion. The garment may have been read from a
/// photograph, but the comparing and counting is the matcher, the colour rules
/// and the care rules that the rest of the app already runs on, so the answer
/// agrees with what the app would say about the garment once it was bought.
library;

import '../care/model/care_symbols.dart';
import '../matching/attribute_matcher.dart';
import '../matching/fingerprint.dart';
import '../outfits/color_harmony.dart';
import '../outfits/model/occasion.dart';
import '../outfits/model/outfit.dart';
import '../outfits/surface_fit.dart';
import '../wardrobe/model/item_color.dart';
import '../wardrobe/model/wardrobe_item.dart';

/// How much trouble it will be to wash.
enum WashingEffort {
  easy('Easy to wash'),
  some('Takes a little care'),
  fussy('Fussy to wash'),

  /// The fabric is not known, so neither is the care. Said, rather than
  /// guessed at: the cautious defaults the resolver falls back to would call
  /// every unread garment fussy.
  unknown('Check the label');

  const WashingEffort(this.label);

  final String label;
}

/// The short answer, for the top of the page.
enum PurchaseAdvice {
  haveOne('You already have one very like it'),
  goodFit('It would earn its place'),
  someUse('It would get some wear'),
  thinkTwice('Think twice'),
  nothingToWear('Nothing you own goes with it yet'),
  newKind('You have nothing like it');

  const PurchaseAdvice(this.label);

  final String label;
}

final class PurchaseCheck {
  const PurchaseCheck({
    required this.candidate,
    required this.alike,
    required this.sameTypeCount,
    required this.outfits,
    required this.goesWith,
    required this.effort,
    required this.effortReasons,
    required this.advice,
  });

  /// The garment being considered, as it would be saved.
  final WardrobeItem candidate;

  /// Owned garments close enough to be the same purchase again, closest first.
  final List<WardrobeItem> alike;

  /// How many of this type are owned already, alike or not.
  final int sameTypeCount;

  /// How many different outfits it would make with owned clothes, or null for
  /// something outfits are not built from, like socks or a scarf.
  final int? outfits;

  /// The owned garments it was found to go with, best first.
  final List<WardrobeItem> goesWith;

  final WashingEffort effort;
  final List<String> effortReasons;
  final PurchaseAdvice advice;
}

/// How alike two garments must score before one is called the other again.
///
/// With brand and size unknown, as they are from a shop photograph, the same
/// type, fabric and colour scores about 0.88 and a clearly different colour
/// about 0.6.
const double _alikeAt = 0.75;

/// The least the colours and surfaces may agree for a pairing to count. Below
/// it sits only the pairing the colour rules call an awkward gap.
const double _goesAt = 0.7;

/// From this many outfits a garment is earning its place.
const int _manyOutfits = 5;

PurchaseCheck checkPurchase(
  WardrobeItem candidate, {
  required List<WardrobeItem> wardrobe,
}) {
  final owned = [
    for (final item in wardrobe)
      if (item.lifecycle.isOwned && item.id != candidate.id) item,
  ];
  final byId = {for (final item in owned) item.id: item};

  final alike = [
    for (final match in const AttributeMatcher()
        .rank(GarmentFingerprint.of(candidate), owned))
      if (match.score >= _alikeAt &&
          _samePattern(candidate, byId[match.itemId]!))
        byId[match.itemId]!,
  ];

  final (outfits, goesWith) = _outfitsWith(candidate, owned);
  final (effort, reasons) = washingEffortOf(candidate);

  return PurchaseCheck(
    candidate: candidate,
    alike: alike,
    sameTypeCount:
        owned.where((i) => i.type.value == candidate.type.value).length,
    outfits: outfits,
    goesWith: goesWith,
    effort: effort,
    effortReasons: reasons,
    advice: _advise(
      alike: alike.isNotEmpty,
      outfits: outfits,
      fussy: effort == WashingEffort.fussy,
    ),
  );
}

PurchaseAdvice _advise({
  required bool alike,
  required int? outfits,
  required bool fussy,
}) {
  if (alike) return PurchaseAdvice.haveOne;
  if (outfits == null) return PurchaseAdvice.newKind;
  if (outfits == 0) return PurchaseAdvice.nothingToWear;
  if (outfits >= _manyOutfits) return PurchaseAdvice.goodFit;
  return fussy ? PurchaseAdvice.thinkTwice : PurchaseAdvice.someUse;
}

/// A striped tee is not another plain one, whatever its colours average to.
/// Only when both patterns are known: silence is not a difference.
bool _samePattern(WardrobeItem x, WardrobeItem y) =>
    x.pattern == null ||
    y.pattern == null ||
    x.pattern!.value == y.pattern!.value;

/// How many outfits [candidate] would make, and with what.
///
/// Counted as a person would: a top makes one with each bottom it goes with, a
/// coat or a pair of shoes makes one with each outfit it goes over or under.
/// Clothes in the wash count, because they will be back.
(int?, List<WardrobeItem>) _outfitsWith(
  WardrobeItem candidate,
  List<WardrobeItem> owned,
) {
  final slot = OutfitSlot.ofType(candidate.type.value);
  if (slot == null || slot == OutfitSlot.accessory) return (null, const []);

  List<WardrobeItem> inSlot(OutfitSlot wanted) => [
        for (final item in owned)
          if (OutfitSlot.ofType(item.type.value) == wanted &&
              _shareOccasion(candidate, item))
            item,
      ];

  final scores = <WardrobeItem, double>{};
  void remember(WardrobeItem item, double score) {
    if (score > (scores[item] ?? 0)) scores[item] = score;
  }

  int pairsWith(List<WardrobeItem> partners) {
    var count = 0;
    for (final partner in partners) {
      final score = _agreement([candidate, partner]);
      if (score < _goesAt) continue;
      count++;
      remember(partner, score);
    }
    return count;
  }

  final int count;
  switch (slot) {
    case OutfitSlot.top:
      count = pairsWith(inSlot(OutfitSlot.bottom));
    case OutfitSlot.bottom:
      count = pairsWith(inSlot(OutfitSlot.top));
    case OutfitSlot.fullBody:
      // An outfit on its own, and another with each pair of shoes and layer
      // that suits it.
      final extras = pairsWith([
        ...inSlot(OutfitSlot.footwear),
        ...inSlot(OutfitSlot.outerwear),
      ]);
      count = extras == 0 ? 1 : extras;
    case OutfitSlot.outerwear || OutfitSlot.footwear:
      var total = pairsWith(inSlot(OutfitSlot.fullBody));
      final bottoms = inSlot(OutfitSlot.bottom);
      for (final top in inSlot(OutfitSlot.top)) {
        for (final bottom in bottoms) {
          final score = _agreement([candidate, top, bottom]);
          if (score < _goesAt) continue;
          total++;
          remember(top, score);
          remember(bottom, score);
        }
      }
      count = total;
    case OutfitSlot.accessory:
      return (null, const []);
  }

  final best = scores.keys.toList()
    ..sort((x, y) => scores[y]!.compareTo(scores[x]!));
  return (count, best);
}

double _agreement(List<WardrobeItem> items) =>
    harmonyOf([
      for (final item in items)
        if (item.colors.value.dominant case final ItemColor color) color,
    ]) *
    surfaceHarmonyOf(items);

/// Whether both are worn for some of the same things: running shorts and a
/// dress shirt agree in colour and are still not an outfit.
bool _shareOccasion(WardrobeItem x, WardrobeItem y) {
  final first = Occasion.forType(x.type.value);
  final second = Occasion.forType(y.type.value);
  return first.isEmpty ||
      second.isEmpty ||
      first.intersection(second).isNotEmpty;
}

/// How much trouble [item] is to wash, and why.
(WashingEffort, List<String>) washingEffortOf(WardrobeItem item) {
  final labelled = item.careLabel != null || item.ownCare != null;
  if (!labelled && item.composition.value.fibers.isEmpty) {
    return (WashingEffort.unknown, const []);
  }

  final care = item.effectiveCare;
  if (care.wash.method == WashMethod.doNotWash) {
    return (
      WashingEffort.fussy,
      [
        care.professional.isAvailable
            ? 'Dry clean only'
            : 'Cannot be washed at home',
      ],
    );
  }

  final byHand = care.wash.method == WashMethod.hand;
  final reasons = [
    if (byHand) 'Wash by hand',
    if (!byHand && care.wash.agitation == Agitation.veryMild)
      'Needs the delicate cycle',
    if (!care.dry.tumbleDryAllowed) 'Keep it out of the dryer',
    if (care.dry.naturalDry == NaturalDryMethod.flatDry) 'Dry it flat',
    if (item.isLikelyToBleed) 'Its color may run in the first few washes',
  ];
  return (
    byHand || reasons.length >= 3
        ? WashingEffort.fussy
        : reasons.isEmpty
            ? WashingEffort.easy
            : WashingEffort.some,
    reasons,
  );
}
