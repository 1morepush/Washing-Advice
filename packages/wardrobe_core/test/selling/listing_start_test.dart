import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/selling_fixtures.dart';

final now = DateTime.utc(2026, 10, 17, 14);

ItemPhoto itemPhoto(
  String uri,
  PhotoRole role, {
  String? cutout,
  bool primary = false,
}) =>
    ItemPhoto(
      uri: uri,
      role: role,
      capturedAt: DateTime.utc(2026, 1, 1),
      cutoutUri: cutout,
      isPrimary: primary,
    );

ListingFacts facts({
  String title = 'Nike vintage crewneck sweatshirt grey',
  ItemType itemType = ItemType.sweatshirt,
  Confident<String>? brand,
  List<String> colors = const ['Grey'],
  String? material,
  Confident<String>? sizeOnTag,
  List<String> styleWords = const ['vintage', 'crewneck'],
  String? era = '90s',
  List<String> visibleFlaws = const [],
}) =>
    ListingFacts(
      title: title,
      itemType: itemType,
      brand: brand,
      colors: colors,
      material: material,
      sizeOnTag: sizeOnTag,
      styleWords: styleWords,
      era: era,
      visibleFlaws: visibleFlaws,
      searchQueries: const SearchQueries(
        depop: 'Nike vintage crewneck sweatshirt grey',
        retail: 'Nike Club Fleece crew sweatshirt grey',
      ),
    );

Confident<String> read(String value, [double confidence = 0.9]) =>
    Confident(value, confidence: confidence, source: Provenance.aiInference);

void main() {
  group('Listing.fromFacts', () {
    test('takes what the photographs showed', () {
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: facts(
          brand: read('Nike'),
          material: '80% cotton, 20% polyester',
          sizeOnTag: read('M'),
          visibleFlaws: const ['small mark on the left cuff'],
        ),
      );

      expect(listing.id, const ListingId('l-1'));
      expect(listing.title, 'Nike vintage crewneck sweatshirt grey');
      expect(listing.itemType, ItemType.sweatshirt);
      expect(listing.brand, 'Nike');
      expect(listing.sizeLabel, 'M');
      expect(listing.colours, [DepopColour.grey]);
      expect(listing.material, '80% cotton, 20% polyester');
      expect(listing.flaws, ['small mark on the left cuff']);
      expect(listing.styleWords, ['vintage', 'crewneck']);
      expect(listing.era, '90s');
    });

    test('is a draft made now, belonging to no garment', () {
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: facts(),
      );

      expect(listing.status, ListingStatus.draft);
      expect(listing.createdAt, now);
      expect(listing.updatedAt, now);
      expect(listing.itemId, isNull);
    });

    test('grades nothing and prices nothing', () {
      // A photograph cannot say how worn something is, and the price comes
      // from evidence the person looks at.
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: facts(brand: read('Nike')),
      );

      expect(listing.condition, isNull);
      expect(listing.priceCents, isNull);
      expect(listing.department, isNull);
      expect(listing.priceSearch, isNull);
      expect(listing.notes, isNull);
    });

    test('keeps the facts, so the editor can show how sure the reading was',
        () {
      final read = facts(
          brand: Confident(
        'Nike',
        confidence: 0.4,
        source: Provenance.aiInference,
      ));
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: read,
      );

      expect(listing.facts, read);
      expect(listing.facts!.brand!.confidence, 0.4);
      expect(listing.facts!.brand!.needsConfirmation, isFalse);
    });

    test('leaves out a brand, size or material the photographs did not show',
        () {
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: facts(),
      );

      expect(listing.brand, isNull);
      expect(listing.sizeLabel, isNull);
      expect(listing.material, isNull);
    });

    test('turns colour names into Depop\'s colours', () {
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: facts(colors: const ['Charcoal', 'Cream']),
      );

      expect(listing.colours, [DepopColour.grey, DepopColour.cream]);
    });

    test('three colours is Multi', () {
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: facts(colors: const ['Red', 'White', 'Blue']),
      );

      expect(listing.colours, [DepopColour.multi]);
    });

    test('takes the photographs it was given, cover first, up to the limit',
        () {
      final photos = [
        for (var i = 0; i < 10; i++)
          ListingPhoto(uri: 'store://$i.jpg', shot: ListingShot.other),
      ];
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: facts(),
        photos: photos,
      );

      expect(listing.photos, hasLength(depopPhotoLimit));
      expect(listing.photos.first.uri, 'store://0.jpg');
      expect(listing.photos.last.uri, 'store://${depopPhotoLimit - 1}.jpg');
    });

    test('a draft from facts can be searched for prices straight away', () {
      final listing = Listing.fromFacts(
        id: const ListingId('l-1'),
        now: now,
        facts: facts(),
      );

      expect(listing.canLookUpPrices, isTrue);
      expect(
        listing.searchQueries!.retail,
        'Nike Club Fleece crew sweatshirt grey',
      );
    });
  });

  group('Listing.empty', () {
    test('is blank: no title, no type, nothing filled in', () {
      final listing = Listing.empty(id: const ListingId('l-2'), now: now);

      expect(listing.id, const ListingId('l-2'));
      expect(listing.status, ListingStatus.draft);
      expect(listing.title, '');
      expect(listing.itemType, ItemType.other);
      expect(listing.brand, isNull);
      expect(listing.sizeLabel, isNull);
      expect(listing.condition, isNull);
      expect(listing.department, isNull);
      expect(listing.colours, isEmpty);
      expect(listing.material, isNull);
      expect(listing.measurements.isEmpty, isTrue);
      expect(listing.flaws, isEmpty);
      expect(listing.styleWords, isEmpty);
      expect(listing.era, isNull);
      expect(listing.priceCents, isNull);
      expect(listing.facts, isNull);
      expect(listing.itemId, isNull);
      expect(listing.createdAt, now);
      expect(listing.updatedAt, now);
    });

    test('is a valid draft that can be saved and read back', () {
      final listing = Listing.empty(id: const ListingId('l-2'), now: now);

      expect(Listing.fromJson(viaText(listing.toJson())), listing);
    });

    test('keeps the photographs it was given, up to the limit', () {
      final photos = [
        for (var i = 0; i < 9; i++)
          ListingPhoto(uri: 'store://$i.jpg', shot: ListingShot.cover),
      ];
      final listing = Listing.empty(
        id: const ListingId('l-2'),
        now: now,
        photos: photos,
      );

      expect(listing.photos, hasLength(depopPhotoLimit));
    });

    test('cannot be searched until it has a title', () {
      final blank = Listing.empty(id: const ListingId('l-2'), now: now);

      expect(blank.canLookUpPrices, isFalse);
      expect(
          blank.copyWith(title: 'Levi\'s 501 jeans').canLookUpPrices, isTrue);
    });

    test('asks for every photograph on the checklist', () {
      final blank = Listing.empty(id: const ListingId('l-2'), now: now);

      expect(blank.missingShots, hasLength(4));
    });
  });
}
