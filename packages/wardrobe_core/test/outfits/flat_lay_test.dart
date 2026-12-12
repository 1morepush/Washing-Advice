import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  LayRect rectOf(List<FlatLayPiece> pieces, String id) =>
      pieces.firstWhere((piece) => piece.item.id.value == id).rect;

  bool inside(LayRect rect) =>
      rect.left >= 0 && rect.top >= 0 && rect.right <= 1 && rect.bottom <= 1;

  test('the top goes above the bottoms and the shoes below both', () {
    final pieces = flatLay([
      buildItem(id: 'shoes', type: ItemType.boots),
      buildItem(id: 'jeans', type: ItemType.jeans),
      buildItem(id: 'top', type: ItemType.sweater),
    ]);
    final top = rectOf(pieces, 'top');
    final jeans = rectOf(pieces, 'jeans');
    final shoes = rectOf(pieces, 'shoes');
    expect(top.bottom, lessThanOrEqualTo(jeans.top + 1e-9));
    expect(jeans.bottom, lessThanOrEqualTo(shoes.top + 1e-9));
    expect(pieces.every((piece) => inside(piece.rect)), isTrue);
  });

  test('a layer goes beside the outfit and is drawn first', () {
    final pieces = flatLay([
      buildItem(id: 'top', type: ItemType.hoodie),
      buildItem(id: 'coat', type: ItemType.coat),
    ]);
    expect(pieces.first.item.id.value, 'coat');
    expect(
      rectOf(pieces, 'coat').left,
      lessThan(rectOf(pieces, 'top').left),
    );
  });

  test('small things go down the right, and nothing leaves the picture', () {
    final pieces = flatLay([
      buildItem(id: 'top', type: ItemType.hoodie),
      for (var i = 0; i < 7; i++)
        buildItem(id: 'scarf$i', type: ItemType.scarf),
    ]);
    // At most five accessories.
    expect(pieces.length, 6);
    final scarf = rectOf(pieces, 'scarf0');
    expect(scarf.left, greaterThan(rectOf(pieces, 'top').right - 1e-9));
    expect(pieces.every((piece) => inside(piece.rect)), isTrue);
  });

  test('two tops share their row side by side', () {
    final pieces = flatLay([
      buildItem(id: 'a', type: ItemType.hoodie),
      buildItem(id: 'b', type: ItemType.sweater),
    ]);
    final a = rectOf(pieces, 'a');
    final b = rectOf(pieces, 'b');
    expect(a.top, b.top);
    expect(a.right, closeTo(b.left, 1e-9));
  });
}
