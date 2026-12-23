import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  WardrobeItem item(
    String id,
    ItemType type, {
    Pattern? pattern,
    Fiber fiber = Fiber.cotton,
    String hex = '#1F2A44',
  }) =>
      WardrobeItem(
        id: ItemId(id),
        name: id,
        type: Confident(type, confidence: 0.9, source: Provenance.aiInference),
        composition: Confident(
          FabricComposition({fiber: 100}),
          confidence: 0.9,
          source: Provenance.tagScan,
        ),
        colors: Confident(
          ColorPalette([ItemColor.fromHex(hex)]),
          confidence: 0.9,
          source: Provenance.aiInference,
        ),
        pattern: pattern == null
            ? null
            : Confident(
                pattern,
                confidence: 0.9,
                source: Provenance.aiInference,
              ),
        care: const CareProfile.unknown(),
        usage: const UsageStats(timesWorn: 5),
        addedAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      );

  group('patterns', () {
    test('every pair is symmetric and within bounds', () {
      for (final x in Pattern.values) {
        for (final y in Pattern.values) {
          final score = patternHarmony(x, y);
          expect(score, patternHarmony(y, x), reason: '$x $y');
          expect(score, inInclusiveRange(0.4, 1), reason: '$x $y');
        }
      }
    });

    test('plain goes with everything', () {
      for (final pattern in Pattern.values) {
        expect(patternHarmony(Pattern.solid, pattern), 1);
        expect(patternHarmony(Pattern.heathered, pattern), 1);
      }
    });

    test('a stripe takes a floral better than it takes a check', () {
      expect(
        patternHarmony(Pattern.striped, Pattern.floral),
        greaterThan(patternHarmony(Pattern.striped, Pattern.checked)),
      );
    });

    test('an unrecorded pattern is not assumed to be plain or to clash', () {
      final outfit = [
        item('shirt', ItemType.dressShirt, pattern: Pattern.striped),
        item('trousers', ItemType.chinos),
      ];
      expect(surfaceHarmonyOf(outfit), 1);
      expect(describeSurfaceClash(outfit), isNull);
      expect(describeSurfaceMatch(outfit), isNull);
    });

    test('a suit is a set, the same check in two colours is a clash', () {
      final jacket = item('jacket', ItemType.blazer, pattern: Pattern.checked);
      final matching =
          item('trousers', ItemType.trousers, pattern: Pattern.checked);
      final other = item(
        'trousers',
        ItemType.trousers,
        pattern: Pattern.checked,
        hex: '#8C2F39',
      );
      expect(surfaceHarmonyOf([jacket, matching]), 1);
      expect(
        describeSurfaceMatch([jacket, matching]),
        'A matching checked set',
      );
      expect(surfaceHarmonyOf([jacket, other]), lessThan(0.5));
      expect(
        describeSurfaceClash([jacket, other]),
        'Two checked pieces that may compete',
      );
    });

    test('a clash down at the shoes counts for less', () {
      final shirt = item('shirt', ItemType.tShirt, pattern: Pattern.striped);
      expect(
        surfaceHarmonyOf([
          shirt,
          item('shoes', ItemType.sneakers, pattern: Pattern.checked),
        ]),
        greaterThan(
          surfaceHarmonyOf([
            shirt,
            item('shorts', ItemType.shorts, pattern: Pattern.checked),
          ]),
        ),
      );
    });

    test('good news is said too', () {
      final shirt =
          item('shirt', ItemType.dressShirt, pattern: Pattern.striped);
      expect(
        describeSurfaceMatch([
          shirt,
          item('chinos', ItemType.chinos, pattern: Pattern.solid),
        ]),
        'One pattern, with plain pieces around it',
      );
      expect(
        describeSurfaceMatch([
          shirt,
          item('skirt', ItemType.skirt, pattern: Pattern.floral),
        ]),
        'Striped with floral, patterns different enough to mix',
      );
    });
  });

  group('textures', () {
    test('sportswear fights tailoring, silk does not fight denim', () {
      final running = item('top', ItemType.activewearTop);
      final blazer = item('blazer', ItemType.blazer);
      final silk = item('silk', ItemType.blouse, fiber: Fiber.silk);
      final jeans = item('jeans', ItemType.jeans);

      expect(surfaceHarmonyOf([running, blazer]), 0.5);
      expect(
        describeSurfaceClash([running, blazer]),
        'Sportswear with something dressier',
      );
      expect(surfaceHarmonyOf([silk, jeans]), 1);
      expect(
        describeSurfaceMatch([silk, jeans]),
        'Something silky against sturdy denim',
      );
    });

    test('a winter knit is not for linen, wool trousers are', () {
      final linen = item('linen', ItemType.dressShirt, fiber: Fiber.linen);
      expect(
        surfaceHarmonyOf(
          [linen, item('jumper', ItemType.sweater, fiber: Fiber.wool)],
        ),
        lessThan(1),
      );
      expect(
        surfaceHarmonyOf(
          [linen, item('trousers', ItemType.trousers, fiber: Fiber.wool)],
        ),
        1,
      );
    });
  });

  test('the builder no longer puts a stripe with a check for being navy', () {
    final suggestions = OutfitBuilder(
      clock: FixedClock(DateTime.utc(2026, 10)),
    ).suggest(
      [
        item('stripe', ItemType.dressShirt, pattern: Pattern.striped),
        item('check', ItemType.trousers, pattern: Pattern.checked),
        item('plain', ItemType.trousers, pattern: Pattern.solid),
      ],
      const OutfitRequest(occasion: Occasion.work, includeFootwear: false),
    );

    expect(suggestions, hasLength(2));
    expect(suggestions.first.itemIds, contains(const ItemId('plain')));
    // Still offered, since it is taste, but it says what to look at.
    expect(
      suggestions.last.reasons,
      contains('Two patterns that may compete: striped and checked'),
    );
  });
}
