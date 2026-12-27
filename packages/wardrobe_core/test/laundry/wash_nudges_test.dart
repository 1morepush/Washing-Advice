import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  List<WardrobeItem> some(
    ItemType type,
    Map<LifecycleState, int> counts,
  ) =>
      [
        for (final MapEntry(key: state, value: n) in counts.entries)
          for (var i = 0; i < n; i++)
            buildItem(
              id: '${type.name}-${state.name}-$i',
              type: type,
              lifecycle: state,
            ),
      ];

  List<WashNudge> nudges(List<WardrobeItem> items) => washNudges(
        items: items,
        loads: const LaundrySorter().sort([
          for (final item in items)
            if (item.lifecycle == LifecycleState.inLaundry) item,
        ]).loads,
      );

  test('says when the clean tees are running out', () {
    final found = nudges(
      some(ItemType.tShirt, {
        LifecycleState.active: 2,
        LifecycleState.inLaundry: 5,
      }),
    );
    final low = found.single as RunningLow;
    expect((low.type, low.clean, low.inBasket), (ItemType.tShirt, 2, 5));
  });

  test('not when more are on the line, or few were ever owned', () {
    expect(
      nudges(
        some(ItemType.tShirt, {
          LifecycleState.active: 1,
          LifecycleState.beingDried: 4,
          LifecycleState.inLaundry: 1,
        }),
      ),
      isEmpty,
    );
    expect(
      nudges(
        some(ItemType.blouse, {
          LifecycleState.active: 1,
          LifecycleState.inLaundry: 1,
        }),
      ),
      isEmpty,
    );
  });

  test('not about what is worn for days, or is packed away', () {
    expect(
      nudges(
        some(ItemType.jeans, {
          LifecycleState.active: 1,
          LifecycleState.inLaundry: 4,
        }),
      ).whereType<RunningLow>(),
      isEmpty,
    );
    expect(
      nudges(
        some(ItemType.shorts, {
          LifecycleState.stored: 6,
          LifecycleState.inLaundry: 1,
        }),
      ),
      isEmpty,
    );
  });

  test('the shortest supply comes first', () {
    final found = nudges([
      ...some(ItemType.tShirt, {
        LifecycleState.active: 2,
        LifecycleState.inLaundry: 5,
      }),
      ...some(ItemType.socks, {LifecycleState.inLaundry: 6}),
    ]);
    expect((found.first as RunningLow).type, ItemType.socks);
  });

  test('says when one load would fill the machine', () {
    final heavy = nudges(
      some(ItemType.hoodie, {
        LifecycleState.active: 3,
        LifecycleState.inLaundry: 7,
      }),
    );
    expect(heavy.single, isA<FullLoad>());
    final light = nudges(some(ItemType.hoodie, {LifecycleState.inLaundry: 2}));
    expect(light, isEmpty);
  });

  test('plurals read as people say them', () {
    expect(pluralLabel(ItemType.tShirt), 'T-shirts');
    expect(pluralLabel(ItemType.dressShirt), 'dress shirts');
    expect(pluralLabel(ItemType.dress), 'dresses');
    expect(pluralLabel(ItemType.socks), 'socks');
    expect(pluralLabel(ItemType.underwear), 'underwear');
    expect(pluralLabel(ItemType.activewearTop), 'activewear tops');
  });
}
