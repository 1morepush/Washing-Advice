/// How many times a garment is worn before it goes in the wash.
///
/// A tee is worn once; jeans are not. Without that the only answer the app had
/// was "everything, every time", which filled the basket with clean clothes,
/// took them out of the outfit ideas, and wore them out in the machine.
///
/// The number is a habit and not a fact about cloth, so the defaults here are
/// ordinary ones and [WardrobeItem.wearsBeforeWash] replaces them for a
/// garment whose owner knows better.
library;

import '../wardrobe/model/item_attributes.dart';
import '../wardrobe/model/wardrobe_item.dart';

/// The usual number of wears between washes, or null for something that is not
/// washed because it was worn: shoes, belts, bags.
int? usualWearsBeforeWash(ItemType type) => switch (type) {
      ItemType.sweater || ItemType.cardigan => 5,
      ItemType.hoodie || ItemType.sweatshirt => 4,
      ItemType.jeans => 6,
      ItemType.trousers || ItemType.chinos || ItemType.skirt => 4,
      ItemType.shorts => 3,
      ItemType.dress || ItemType.jumpsuit => 2,
      ItemType.jacket || ItemType.coat => 20,
      ItemType.blazer || ItemType.vest => 8,
      ItemType.bra => 3,
      ItemType.pajamas => 3,
      ItemType.robe => 5,
      ItemType.scarf => 8,
      ItemType.hat || ItemType.gloves => 12,
      ItemType.tie || ItemType.belt => null,
      ItemType.bathTowel || ItemType.handTowel => 3,
      _ when !type.isWashable && type.kind != ItemKind.accessory => null,
      _ => 1,
    };

extension WashDue on WardrobeItem {
  /// Wears before a wash, or null when wearing it never sends it to the
  /// basket.
  int? get wearLimit => switch (wearsBeforeWash) {
        null => usualWearsBeforeWash(type.value),
        0 => null,
        final int own => own,
      };

  /// How many more times it can be worn before it is due, or null when wearing
  /// never makes it due.
  int? get wearsLeft {
    final limit = wearLimit;
    if (limit == null) return null;
    final left = limit - usage.wearsSinceWash;
    return left < 0 ? 0 : left;
  }

  /// Whether it has been worn as often as it should be since its last wash.
  bool get isDueForWash => wearsLeft == 0 && usage.wearsSinceWash > 0;

  /// Whether one more wear would make it due.
  bool get isDueAfterNextWear => (wearsLeft ?? 2) <= 1;
}
