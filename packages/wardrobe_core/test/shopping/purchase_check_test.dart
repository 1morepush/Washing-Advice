import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  PurchaseCheck check(WardrobeItem item, List<WardrobeItem> owned) =>
      checkPurchase(item, wardrobe: owned);

  group('already owning one', () {
    test('the same shirt in the same color is the same purchase again', () {
      final result = check(
        buildItem(id: 'new', colors: [Colors.navy]),
        [
          buildItem(id: 'mine', colors: [Colors.navy], brand: 'Uniqlo'),
          buildItem(id: 'jeans', type: ItemType.jeans, colors: [Colors.grey]),
        ],
      );
      expect(result.alike.map((i) => i.id.value), ['mine']);
      expect(result.advice, PurchaseAdvice.haveOne);
    });

    test('another color of the same type is counted, not called alike', () {
      final result = check(
        buildItem(id: 'new', colors: [Colors.navy]),
        [
          buildItem(id: 'red', colors: [Colors.red]),
        ],
      );
      expect(result.alike, isEmpty);
      expect(result.sameTypeCount, 1);
    });

    test('a striped one is not another plain one', () {
      final result = check(
        buildItem(id: 'new', pattern: Pattern.striped),
        [buildItem(id: 'mine', pattern: Pattern.solid)],
      );
      expect(result.alike, isEmpty);
    });

    test('one that was sold is not owned', () {
      final result = check(
        buildItem(id: 'new'),
        [buildItem(id: 'sold', lifecycle: LifecycleState.sold)],
      );
      expect(result.alike, isEmpty);
      expect(result.sameTypeCount, 0);
    });
  });

  group('outfits', () {
    final bottoms = [
      for (var i = 0; i < 6; i++)
        buildItem(id: 'b$i', type: ItemType.chinos, colors: [Colors.black]),
    ];

    test('a top makes one with each bottom it goes with', () {
      final result = check(buildItem(id: 'new', colors: [Colors.white]), [
        ...bottoms,
      ]);
      expect(result.outfits, 6);
      expect(result.goesWith, hasLength(6));
      expect(result.advice, PurchaseAdvice.goodFit);
    });

    test('clothes in the wash still count', () {
      final result = check(buildItem(id: 'new', colors: [Colors.white]), [
        buildItem(
          id: 'wet',
          type: ItemType.jeans,
          colors: [Colors.navy],
          lifecycle: LifecycleState.beingWashed,
        ),
      ]);
      expect(result.outfits, 1);
    });

    test('shoes make one with each top and bottom that go together', () {
      final result = check(
        buildItem(id: 'new', type: ItemType.sneakers, colors: [Colors.white]),
        [
          buildItem(id: 't1', colors: [Colors.black]),
          buildItem(id: 't2', colors: [Colors.white]),
          buildItem(id: 'b', type: ItemType.jeans, colors: [Colors.black]),
        ],
      );
      expect(result.outfits, 2);
    });

    test('nothing to wear it with is said', () {
      final result = check(buildItem(id: 'new'), const []);
      expect(result.outfits, 0);
      expect(result.advice, PurchaseAdvice.nothingToWear);
    });

    test('socks are not counted in outfits', () {
      final result = check(
        buildItem(id: 'new', type: ItemType.socks),
        bottoms,
      );
      expect(result.outfits, isNull);
      expect(result.advice, PurchaseAdvice.newKind);
    });
  });

  group('washing', () {
    test('ordinary cotton is easy', () {
      expect(washingEffortOf(buildItem()).$1, WashingEffort.easy);
    });

    test('hand wash is fussy, and says why', () {
      final (effort, reasons) =
          washingEffortOf(buildItem(careInstructions: handWashCare));
      expect(effort, WashingEffort.fussy);
      expect(
        reasons,
        ['Wash by hand', 'Keep it out of the dryer', 'Dry it flat'],
      );
    });

    test('an unknown fabric is not called fussy', () {
      expect(
        washingEffortOf(
          buildItem(composition: const {}, care: const CareProfile.unknown()),
        ).$1,
        WashingEffort.unknown,
      );
    });
  });
}
