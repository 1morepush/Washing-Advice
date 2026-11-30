import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/selling_fixtures.dart';

Listing _listing({
  String title = 'Nike vintage crewneck sweatshirt grey',
  ItemType itemType = ItemType.sweatshirt,
  DepopDepartment? department = DepopDepartment.men,
  String? brand = 'Nike',
  String? sizeLabel = 'M',
  DepopCondition? condition = DepopCondition.usedExcellent,
  List<DepopColour> colours = const [DepopColour.grey],
  int? priceCents = 3000,
  int? shippingDiscountCents,
}) =>
    Listing(
      id: const ListingId('f-1'),
      createdAt: listingCreated,
      updatedAt: listingCreated,
      title: title,
      itemType: itemType,
      department: department,
      brand: brand,
      sizeLabel: sizeLabel,
      condition: condition,
      colours: colours,
      priceCents: priceCents,
      shippingDiscountCents: shippingDiscountCents,
    );

DepopFormField _field(Listing listing, String key) =>
    depopFormFields(listing).firstWhere((field) => field.key == key);

void main() {
  group('depopFormFields', () {
    test("follows Depop's form from top to bottom", () {
      expect(
        [for (final field in depopFormFields(_listing())) field.key],
        [
          'description',
          'category',
          'brand',
          'condition',
          'size',
          'colour',
          'price',
          'shipping',
        ],
      );
    });

    test('the description is exactly what the editor composes', () {
      final listing = _listing();
      final field = _field(listing, 'description');

      expect(field.value, composeDescription(listing));
      expect(field.copyText, composeDescription(listing));
      expect(field.entry, DepopEntry.typed);
    });

    test('the price is copied without the dollar sign Depop already shows', () {
      final whole = _field(_listing(priceCents: 3000), 'price');
      expect(whole.value, r'$30.00');
      expect(whole.copyText, '30');

      final cents = _field(_listing(priceCents: 2450), 'price');
      expect(cents.copyText, '24.50');
    });

    test('a picked field is never offered to copy', () {
      for (final field in depopFormFields(_listing())) {
        if (field.entry == DepopEntry.picked) {
          expect(field.copyText, isNull, reason: field.key);
        }
      }
    });

    test('the category leads with the department when there is one', () {
      expect(
        _field(_listing(), 'category').value,
        'Men › ${depopCategoryFor(ItemType.sweatshirt, DepopDepartment.men)}',
      );
    });

    test('without a department, a category that differs by side is missing',
        () {
      final field = _field(
        _listing(itemType: ItemType.blouse, department: null),
        'category',
      );
      expect(field.hasValue, isFalse);
      expect(field.missing, contains('Men or Women'));
    });

    test('a missing value says what to do and offers nothing to copy', () {
      final listing = _listing(
        brand: '  ',
        sizeLabel: null,
        condition: null,
        colours: const [],
        priceCents: null,
      );
      for (final key in ['brand', 'size', 'condition', 'colour', 'price']) {
        final field = _field(listing, key);
        expect(field.hasValue, isFalse, reason: key);
        expect(field.copyText, isNull, reason: key);
        expect(field.missing, isNotEmpty, reason: key);
      }
    });

    test('an untitled listing has no description to paste', () {
      final field = _field(_listing(title: ''), 'description');
      // A description can still carry other lines; what matters is that an
      // empty one is never offered as something to paste.
      if (composeDescription(_listing(title: '')).isEmpty) {
        expect(field.hasValue, isFalse);
        expect(field.copyText, isNull);
      } else {
        expect(field.copyText, field.value);
      }
    });

    test('two colours are named together', () {
      final field = _field(
        _listing(colours: const [DepopColour.navy, DepopColour.white]),
        'colour',
      );
      expect(field.label, 'Colours');
      expect(field.value, 'Navy, White');
    });

    test('the shipping discount appears only when there is one', () {
      expect(
        depopFormFields(_listing()).map((f) => f.key),
        isNot(contains('shipping-discount')),
      );

      final field = _field(
        _listing(shippingDiscountCents: 400),
        'shipping-discount',
      );
      expect(field.value, r'$4.00');
      expect(field.copyText, '4');
    });
  });

  group('plainUsdAmount', () {
    test('drops the cents only when there are none', () {
      expect(plainUsdAmount(100), '1');
      expect(plainUsdAmount(105), '1.05');
      expect(plainUsdAmount(12990), '129.90');
    });
  });
}
