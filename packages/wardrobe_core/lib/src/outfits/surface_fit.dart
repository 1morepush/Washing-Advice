/// Whether patterns and textures sit together.
///
/// The companion to `color_harmony.dart`, and kept apart from it for the same
/// reason: this is taste, so it lives in one small file as rules somebody can
/// read and argue with.
///
/// Three things hold throughout:
///
/// * **What was not recorded is not judged.** A garment with no pattern on
///   record is not assumed plain, and a fabric that is unknown has no texture.
///   Neither raises nor lowers a score.
/// * **Only what the wardrobe knows.** It records that a shirt is striped, not
///   whether the stripe is a pinstripe or a deckchair. Scale is therefore not
///   judged here; it is what the Stylist is asked about.
/// * **A clash is a weak suggestion, never a forbidden one.** Scores multiply
///   the colour score and never reach zero.
library;

import '../wardrobe/model/fabric.dart';
import '../wardrobe/model/item_attributes.dart';
import '../wardrobe/model/item_color.dart';
import '../wardrobe/model/wardrobe_item.dart';
import 'model/outfit.dart';

/// How a pattern behaves next to another one.
enum _PatternFamily {
  /// Reads as plain from across a room.
  plain,
  lines,
  checks,

  /// Florals and dots: shapes scattered on a ground.
  motif,

  /// The pattern is the point of the garment, and wants to be the only one.
  statement,

  /// Patterned, but the record does not say how.
  unnamed,
}

_PatternFamily _familyOf(Pattern pattern) => switch (pattern) {
      Pattern.solid || Pattern.heathered => _PatternFamily.plain,
      Pattern.striped => _PatternFamily.lines,
      Pattern.checked || Pattern.plaid => _PatternFamily.checks,
      Pattern.floral || Pattern.polkaDot => _PatternFamily.motif,
      Pattern.graphic ||
      Pattern.camouflage ||
      Pattern.animalPrint ||
      Pattern.colorBlock =>
        _PatternFamily.statement,
      Pattern.other => _PatternFamily.unnamed,
    };

/// How well two patterns sit together, `0..1`. Symmetric.
///
/// Anything with a plain piece is 1: that is what plain pieces are for.
double patternHarmony(Pattern x, Pattern y) {
  final a = _familyOf(x);
  final b = _familyOf(y);
  if (a == _PatternFamily.plain || b == _PatternFamily.plain) return 1;
  if (a == _PatternFamily.statement && b == _PatternFamily.statement) {
    return 0.4;
  }
  if (a == _PatternFamily.statement || b == _PatternFamily.statement) {
    return 0.5;
  }
  if (a == _PatternFamily.unnamed || b == _PatternFamily.unnamed) return 0.65;

  // Two sets of straight lines at different spacings shimmer against each
  // other, and two checks are the hardest pair of all.
  if (a == _PatternFamily.checks && b == _PatternFamily.checks) return 0.45;
  final families = {a, b};
  if (families.containsAll({_PatternFamily.lines, _PatternFamily.checks})) {
    return 0.5;
  }
  // The one mix with a name for working: a stripe is regular enough to act as
  // a ground for a flower or a dot.
  if (families.containsAll({_PatternFamily.lines, _PatternFamily.motif})) {
    return 0.85;
  }
  return 0.6;
}

/// How a garment's surface reads, where the record settles it.
enum Texture {
  /// Performance fabric, made for sweating in.
  sporty,

  /// Blazers, dress shirts, dress shoes.
  tailored,

  /// Silk and its imitations: light and shiny.
  silky,

  /// Denim.
  rugged,

  /// Winter knits and coats in wool, cashmere or down.
  cosy,

  /// Linen and ramie: open, creased, for heat.
  airy,
}

/// The texture of [item], or null when its type and fibre do not say.
Texture? textureOf(WardrobeItem item) {
  final type = item.type.value;
  switch (type) {
    case ItemType.activewearTop || ItemType.activewearBottom:
      return Texture.sporty;
    case ItemType.jeans:
      return Texture.rugged;
    default:
      break;
  }

  // Fibre before tailoring: a linen shirt is a linen shirt first.
  switch (item.composition.value.dominantFiber) {
    case Fiber.silk || Fiber.acetate:
      return Texture.silky;
    case Fiber.linen || Fiber.ramie:
      return Texture.airy;
    case Fiber.wool || Fiber.cashmere || Fiber.down
        // Wool trousers are worn all year, so only the pieces that are
        // unmistakably for winter.
        when type == ItemType.sweater ||
            type == ItemType.cardigan ||
            type == ItemType.coat:
      return Texture.cosy;
    default:
      break;
  }

  return switch (type) {
    ItemType.blazer ||
    ItemType.dressShirt ||
    ItemType.dressShoes ||
    ItemType.tie =>
      Texture.tailored,
    _ => null,
  };
}

/// How well two textures sit together, `0..1`. Symmetric.
///
/// Most pairs are fine and score 1. Contrast is not a fault: silk with denim
/// is a good idea. What is marked down is two garments dressed for different
/// days.
double textureHarmony(Texture x, Texture y) {
  final pair = {x, y};
  if (pair.contains(Texture.sporty) &&
      (pair.contains(Texture.tailored) || pair.contains(Texture.silky))) {
    return 0.5;
  }
  if (pair.containsAll({Texture.cosy, Texture.airy})) return 0.7;
  return 1;
}

/// Pattern and texture across a whole outfit, `0..1`.
///
/// The worst pair, like `harmonyOf` and for the same reason. 1 when nothing
/// recorded gives cause for an opinion.
double surfaceHarmonyOf(List<WardrobeItem> items) {
  var worst = 1.0;
  for (final (x, y) in _pairs(items)) {
    final pattern = _patternScore(x, y);
    final texture = _textureScore(x, y);
    if (pattern < worst) worst = pattern;
    if (texture < worst) worst = texture;
  }
  return worst;
}

/// What is wrong with how these pieces' surfaces meet, or null when nothing
/// is. Names the worst pair, since that is the one the person will question.
String? describeSurfaceClash(List<WardrobeItem> items) {
  String? note;
  var worst = _worthMentioning;
  for (final (x, y) in _pairs(items)) {
    final pattern = _patternScore(x, y);
    if (pattern < worst) {
      worst = pattern;
      final (a, b) = (x.pattern!.value, y.pattern!.value);
      note = a == b
          ? 'Two ${_word(a)} pieces that may compete'
          : 'Two patterns that may compete: ${_word(a)} and ${_word(b)}';
    }
    final texture = _textureScore(x, y);
    if (texture < worst) {
      worst = texture;
      note = {textureOf(x), textureOf(y)}.contains(Texture.sporty)
          ? 'Sportswear with something dressier'
          : 'Winter knit with summer linen';
    }
  }
  return note;
}

/// What is right about how these pieces' surfaces meet, or null when there is
/// nothing to say. Silent whenever [describeSurfaceClash] is not.
String? describeSurfaceMatch(List<WardrobeItem> items) {
  if (describeSurfaceClash(items) != null) return null;

  final patterned = [
    for (final item in items)
      if (_isPatterned(item)) item,
  ];
  if (patterned.length == 2) {
    final (a, b) = (patterned[0], patterned[1]);
    if (_isSet(a, b)) return 'A matching ${_word(a.pattern!.value)} set';
    return '${_capitalised(_word(a.pattern!.value))} with '
        '${_word(b.pattern!.value)}, patterns different enough to mix';
  }
  // Only when every other piece is on record as plain. "Nothing else is
  // patterned" is not something an unrecorded pattern can support.
  final allKnown = items.every((item) => item.pattern != null);
  if (patterned.length == 1 && items.length > 1 && allKnown) {
    return 'One pattern, with plain pieces around it';
  }

  final textures = {for (final item in items) textureOf(item)};
  if (textures.containsAll({Texture.silky, Texture.rugged})) {
    return 'Something silky against sturdy denim';
  }
  return null;
}

/// Pairs scoring below this get a sentence.
const double _worthMentioning = 0.8;

Iterable<(WardrobeItem, WardrobeItem)> _pairs(List<WardrobeItem> items) sync* {
  for (var i = 0; i < items.length; i++) {
    for (var j = i + 1; j < items.length; j++) {
      yield (items[i], items[j]);
    }
  }
}

bool _isPatterned(WardrobeItem item) => switch (item.pattern?.value) {
      null => false,
      final pattern => _familyOf(pattern) != _PatternFamily.plain,
    };

double _patternScore(WardrobeItem x, WardrobeItem y) {
  final (a, b) = (x.pattern?.value, y.pattern?.value);
  if (a == null || b == null) return 1;
  if (_isSet(x, y)) return 1;
  final score = patternHarmony(a, b);
  // Shoes are small and far from the shirt, so a clash with them costs half.
  return _isFootwear(x) || _isFootwear(y) ? (1 + score) / 2 : score;
}

double _textureScore(WardrobeItem x, WardrobeItem y) {
  final (a, b) = (textureOf(x), textureOf(y));
  return a == null || b == null ? 1 : textureHarmony(a, b);
}

/// Two pieces cut from the same cloth: a suit, a co-ord.
///
/// The same pattern in what the eye takes for the same colour is deliberate,
/// where the same pattern in two colours is the clash this file exists for.
/// CIEDE2000 below about 5 reads as one colour.
bool _isSet(WardrobeItem x, WardrobeItem y) {
  final pattern = x.pattern?.value;
  if (pattern == null || pattern != y.pattern?.value) return false;
  if (_isFootwear(x) || _isFootwear(y)) return false;
  final (a, b) = (x.colors.value.dominant, y.colors.value.dominant);
  return a != null && b != null && ItemColor.difference(a, b) < 5;
}

bool _isFootwear(WardrobeItem item) =>
    OutfitSlot.ofType(item.type.value) == OutfitSlot.footwear;

String _word(Pattern pattern) => switch (pattern) {
      Pattern.other => 'patterned',
      _ => pattern.label.toLowerCase(),
    };

String _capitalised(String word) =>
    '${word[0].toUpperCase()}${word.substring(1)}';
