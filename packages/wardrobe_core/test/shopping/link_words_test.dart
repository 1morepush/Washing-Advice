import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  LinkWords read(String url) => readLinkWords(Uri.parse(url));

  test('a product address says what it is', () {
    final words = read(
      'https://shop.example/men/products/navy-merino-wool-sweater-p1234.html',
    );
    expect(words.type, ItemType.sweater);
    expect(words.color, ColorFamily.navy);
    expect(words.fiber, Fiber.wool);
    expect(words.name, 'Navy merino wool sweater');
  });

  test('the last noun wins', () {
    expect(read('https://a.example/blue-shirt-dress').type, ItemType.dress);
    expect(read('https://a.example/black-jean-jacket').type, ItemType.jacket);
    expect(
      read('https://a.example/white-oxford-shirt').type,
      ItemType.dressShirt,
    );
    expect(read('https://a.example/graphic-t-shirt').type, ItemType.tShirt);
  });

  test('the department helps when the product does not say', () {
    expect(read('https://a.example/womens-jeans/501').type, ItemType.jeans);
  });

  test('an address with only numbers says nothing', () {
    expect(read('https://a.example/dp/12345').isEmpty, isTrue);
  });

  test('the link is found in shared text', () {
    expect(
      shopLinkIn('Look at this! https://shop.example/red-dress.')?.toString(),
      'https://shop.example/red-dress',
    );
    expect(shopLinkIn('shop.example/red-dress')?.host, 'shop.example');
    expect(shopLinkIn('a red dress'), isNull);
    expect(shopLinkIn('javascript:alert(1)'), isNull);
    expect(shopLinkIn(''), isNull);
  });
}
