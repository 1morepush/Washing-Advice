import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  WardrobeItem worn(ItemType type, int since, {int? own}) => buildItem(
        type: type,
        usage: UsageStats(timesWorn: since, wearsSinceWash: since),
      ).copyWith(wearsBeforeWash: own);

  test('a tee is due after one wear and jeans are not', () {
    expect(worn(ItemType.tShirt, 1).isDueForWash, isTrue);
    expect(worn(ItemType.jeans, 1).isDueForWash, isFalse);
    expect(worn(ItemType.jeans, 5).isDueAfterNextWear, isTrue);
    expect(worn(ItemType.jeans, 6).isDueForWash, isTrue);
    expect(worn(ItemType.jeans, 9).wearsLeft, 0);
  });

  test('nothing unworn is due', () {
    for (final type in ItemType.values) {
      expect(worn(type, 0).isDueForWash, isFalse, reason: type.name);
    }
  });

  test('shoes, bags and belts never go in the basket for being worn', () {
    for (final type in [
      ItemType.sneakers,
      ItemType.boots,
      ItemType.belt,
      ItemType.handbag,
    ]) {
      expect(worn(type, 50).wearLimit, isNull, reason: type.name);
      expect(worn(type, 50).isDueForWash, isFalse, reason: type.name);
    }
  });

  test("the owner's own number wins, and 0 means never", () {
    expect(worn(ItemType.jeans, 2, own: 2).isDueForWash, isTrue);
    expect(worn(ItemType.tShirt, 1, own: 2).isDueForWash, isFalse);
    expect(worn(ItemType.tShirt, 9, own: 0).isDueForWash, isFalse);
  });

  test('the number is kept, and taking it back is too', () {
    final item = buildItem().copyWith(wearsBeforeWash: 3);
    expect(WardrobeItem.fromJson(item.toJson()).wearsBeforeWash, 3);
    expect(item.copyWith(clearWearsBeforeWash: true).wearsBeforeWash, isNull);
    expect(buildItem().toJson().containsKey('wearsBeforeWash'), isFalse);
  });

  test('the later of two answers survives a sync', () {
    final mine = buildItem();
    final theirs = mine.copyWith(
      wearsBeforeWash: 4,
      updatedAt: mine.updatedAt.add(const Duration(hours: 1)),
    );
    expect(mine.mergedWith(theirs).item.wearsBeforeWash, 4);
    expect(theirs.mergedWith(mine).item.wearsBeforeWash, 4);
  });
}
