/// Where each garment goes in a picture of an outfit laid out flat.
///
/// The arrangement people use when they photograph an outfit on the bed: the
/// top above the bottoms, the shoes underneath, a jacket beside the top and
/// the small things down the other side. This works out the boxes; drawing
/// the garments into them is the app's.
///
/// Boxes are fractions of the picture (0 to 1 across and down), so the same
/// layout draws at any size. A garment is drawn to fit inside its box, never
/// stretched, so the boxes may be generous.
library;

import '../wardrobe/model/wardrobe_item.dart';
import 'model/outfit.dart';

/// A box in fractions of the picture.
final class LayRect {
  const LayRect(this.left, this.top, this.width, this.height);

  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;

  @override
  String toString() => 'LayRect($left, $top, $width, $height)';
}

/// One garment and its box.
final class FlatLayPiece {
  const FlatLayPiece(this.item, this.rect);

  final WardrobeItem item;
  final LayRect rect;
}

/// Width over height of the picture: 4:5, the shape a phone's photo grid and
/// most feeds show whole.
const flatLayAspect = 4 / 5;

/// The boxes for [items], in the order to draw them (back to front).
///
/// Garments that play no part in an outfit (underwear, towels) are left out.
/// Two garments in the same place share it side by side.
List<FlatLayPiece> flatLay(List<WardrobeItem> items) {
  final bySlot = <OutfitSlot, List<WardrobeItem>>{};
  for (final item in items) {
    final slot = OutfitSlot.ofType(item.type.value);
    if (slot == null) continue;
    (bySlot[slot] ??= []).add(item);
  }
  final tops = bySlot[OutfitSlot.top] ?? const <WardrobeItem>[];
  final bottoms = bySlot[OutfitSlot.bottom] ?? const <WardrobeItem>[];
  final whole = bySlot[OutfitSlot.fullBody] ?? const <WardrobeItem>[];
  final layers = bySlot[OutfitSlot.outerwear] ?? const <WardrobeItem>[];
  final shoes = bySlot[OutfitSlot.footwear] ?? const <WardrobeItem>[];
  final extras = bySlot[OutfitSlot.accessory] ?? const <WardrobeItem>[];

  // The middle column holds the outfit itself. It moves right when there is a
  // layer to put beside it, and narrows when there are small things to go
  // down the right.
  final left = layers.isEmpty ? 0.14 : 0.36;
  final right = extras.isEmpty ? 0.86 : 0.76;
  final width = right - left;

  final pieces = <FlatLayPiece>[];

  // Layers first: a jacket sits behind the top's sleeve, not over it.
  _stack(pieces, layers, const LayRect(0.03, 0.05, 0.36, 0.5), across: false);

  // The rows of the middle column, top to bottom, with how tall each is.
  final rows = <(List<WardrobeItem>, double)>[
    if (whole.isNotEmpty && tops.isEmpty && bottoms.isEmpty)
      (whole, 0.7)
    else ...[
      if (tops.isNotEmpty || whole.isNotEmpty) ([...whole, ...tops], 0.36),
      if (bottoms.isNotEmpty) (bottoms, 0.38),
    ],
    if (shoes.isNotEmpty) (shoes, 0.16),
  ];
  final used = rows.fold<double>(0, (sum, row) => sum + row.$2);
  // Centre the column on the picture's height.
  var y = ((1 - used) / 2).clamp(0.03, 0.5);
  for (final (row, height) in rows) {
    _stack(pieces, row, LayRect(left, y, width, height), across: true);
    y += height;
  }

  // Small things down the right, one square each, at most five.
  final shown = extras.take(5).toList();
  if (shown.isNotEmpty) {
    const size = 0.18;
    final gap = 0.02;
    final total = shown.length * size + (shown.length - 1) * gap;
    var top = ((1 - total * flatLayAspect) / 2).clamp(0.03, 0.5);
    for (final item in shown) {
      pieces.add(FlatLayPiece(item, LayRect(0.79, top, size, size * 0.8)));
      top += (size + gap) * flatLayAspect;
    }
  }
  return pieces;
}

/// Shares [box] among [items]: side by side when [across], else one above the
/// other.
void _stack(
  List<FlatLayPiece> into,
  List<WardrobeItem> items,
  LayRect box, {
  required bool across,
}) {
  if (items.isEmpty) return;
  final n = items.length;
  for (var i = 0; i < n; i++) {
    into.add(
      FlatLayPiece(
        items[i],
        across
            ? LayRect(
                box.left + box.width * i / n,
                box.top,
                box.width / n,
                box.height,
              )
            : LayRect(
                box.left,
                box.top + box.height * i / n,
                box.width,
                box.height / n,
              ),
      ),
    );
  }
}
