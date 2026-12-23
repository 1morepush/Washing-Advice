import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  test('everyday colors get their everyday names', () {
    expect(ColorFamily.of(Colors.white), ColorFamily.white);
    expect(ColorFamily.of(Colors.black), ColorFamily.black);
    expect(ColorFamily.of(Colors.navy), ColorFamily.navy);
    expect(ColorFamily.of(Colors.charcoal), ColorFamily.gray);
    expect(ColorFamily.of(Colors.grey), ColorFamily.gray);
    expect(ColorFamily.of(Colors.red), ColorFamily.red);
    expect(ColorFamily.of(Colors.royalBlue), ColorFamily.blue);
    expect(ColorFamily.of(Colors.pastelPink), ColorFamily.pink);
    expect(ColorFamily.of(Colors.khaki), ColorFamily.beige);
    expect(
      ColorFamily.of(ItemColor.fromHex('#2F5D3A')),
      ColorFamily.green,
    );
  });

  test('every family is its own swatch', () {
    for (final family in ColorFamily.values) {
      expect(ColorFamily.of(family.swatch), family);
    }
  });
}
