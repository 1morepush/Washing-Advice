/// Reasons to put a wash on, before the drawer is empty.
///
/// Two, and only two: something you wear every day is running out, or there is
/// a full drum's worth of one kind waiting. Anything more would be noise, and
/// a reminder people learn to ignore reminds nobody.
library;

import '../wardrobe/model/item_attributes.dart';
import '../wardrobe/model/lifecycle.dart';
import '../wardrobe/model/wardrobe_item.dart';
import 'model/laundry_load.dart';
import 'wears_before_wash.dart';

sealed class WashNudge {
  const WashNudge();

  /// What it is about, the same from one day to the next, so that "Not now"
  /// can be about this and not about the next one.
  String get key;
}

/// Down to the last few of [type], with more waiting in the basket.
final class RunningLow extends WashNudge {
  const RunningLow({
    required this.type,
    required this.clean,
    required this.inBasket,
  });

  final ItemType type;
  final int clean;
  final int inBasket;

  @override
  String get key => 'low:${type.name}';
}

/// [load] fills the machine as it stands.
final class FullLoad extends WashNudge {
  const FullLoad(this.load);

  final LaundryLoad load;

  @override
  String get key => 'full:${load.label}';
}

/// How much of the drum a load has to fill to be called full.
const _full = 0.75;

/// A kind of garment owned in at least this number is worth counting; two
/// blouses with one in the wash is a Tuesday and not a shortage.
const _worthCounting = 4;

/// Down to this many clean is running low.
const _low = 2;

/// What is worth saying about [items], most pressing first.
///
/// [loads] is the plan for what is in the basket, and [capacityKg] the drum's
/// rated size.
List<WashNudge> washNudges({
  required Iterable<WardrobeItem> items,
  required Iterable<LaundryLoad> loads,
  double capacityKg = 7,
}) {
  final byType = <ItemType, List<WardrobeItem>>{};
  for (final item in items) {
    // Only what is worn once and washed. Being down to one clean pair of
    // jeans is normal; down to one clean pair of socks is not.
    if (item.wearLimit != 1) continue;
    if (item.lifecycle != LifecycleState.active &&
        !item.lifecycle.isInLaundryCycle) {
      continue;
    }
    byType.putIfAbsent(item.type.value, () => []).add(item);
  }

  int inState(List<WardrobeItem> of, bool Function(LifecycleState) state) =>
      of.where((item) => state(item.lifecycle)).length;

  final low = <RunningLow>[];
  for (final MapEntry(key: type, value: all) in byType.entries) {
    if (all.length < _worthCounting) continue;
    final clean = inState(all, (s) => s == LifecycleState.active);
    final basket = inState(all, (s) => s == LifecycleState.inLaundry);
    // What is in the machine or on the line is on its way already.
    final coming = all.length - clean - basket;
    if (basket == 0 || clean + coming > _low) continue;
    low.add(RunningLow(type: type, clean: clean, inBasket: basket));
  }
  low.sort((a, b) {
    final byClean = a.clean.compareTo(b.clean);
    return byClean != 0 ? byClean : b.inBasket.compareTo(a.inBasket);
  });

  // Compared by the room it takes, which for a hoodie is more than it weighs.
  double fill(LaundryLoad load) =>
      load.items.fold(0.0, (sum, item) => sum + item.drumLoadGrams) /
      1000 /
      capacityKg;
  final full = [
    for (final load in loads)
      if (fill(load) >= _full) load,
  ]..sort((a, b) => fill(b).compareTo(fill(a)));

  return [...low, for (final load in full) FullLoad(load)];
}

/// [type] in the plural, for "2 clean T-shirts".
String pluralLabel(ItemType type) {
  final label = type.label;
  final lower = label.startsWith('T-') ? label : label.toLowerCase();
  return switch (type) {
    ItemType.underwear || ItemType.swimwear => lower,
    ItemType.activewearTop => 'activewear tops',
    ItemType.activewearBottom => 'activewear bottoms',
    _ when lower.endsWith('ss') => '${lower}es',
    _ when lower.endsWith('s') => lower,
    _ => '${lower}s',
  };
}
