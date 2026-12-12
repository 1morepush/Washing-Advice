import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  group('seasonLeanOf', () {
    test('the seasons given win over the type', () {
      expect(
        seasonLeanOf(buildItem(type: ItemType.coat, seasons: {Season.summer})),
        SeasonLean.warm,
      );
      expect(
        seasonLeanOf(
          buildItem(type: ItemType.shorts, seasons: {Season.allSeason}),
        ),
        SeasonLean.any,
      );
      expect(
        seasonLeanOf(buildItem(seasons: {Season.autumn, Season.winter})),
        SeasonLean.cold,
      );
      // Spring and autumn alone is a between-seasons piece: left out.
      expect(
        seasonLeanOf(buildItem(seasons: {Season.spring, Season.autumn})),
        SeasonLean.any,
      );
    });

    test('with no seasons, only plain types lean', () {
      expect(seasonLeanOf(buildItem(type: ItemType.shorts)), SeasonLean.warm);
      expect(seasonLeanOf(buildItem(type: ItemType.sandals)), SeasonLean.warm);
      expect(seasonLeanOf(buildItem(type: ItemType.coat)), SeasonLean.cold);
      expect(seasonLeanOf(buildItem(type: ItemType.sweater)), SeasonLean.cold);
      expect(seasonLeanOf(buildItem(type: ItemType.jeans)), SeasonLean.any);
      expect(seasonLeanOf(buildItem(type: ItemType.hoodie)), SeasonLean.any);
    });
  });

  group('swapSeasonFor', () {
    test('a cold or warm spell, and nothing in between', () {
      expect(swapSeasonFor([8, 10, 11, 12]), SwapSeason.cold);
      expect(swapSeasonFor([18, 20, 19]), SwapSeason.warm);
      expect(swapSeasonFor([14, 15, 16]), isNull);
    });

    test('too few days say nothing', () {
      expect(swapSeasonFor([2, 3]), isNull);
      expect(swapSeasonFor(const []), isNull);
    });
  });

  group('planSwap', () {
    final shorts = buildItem(id: 'shorts', type: ItemType.shorts);
    final coat = buildItem(id: 'coat', type: ItemType.coat);
    final storedCoat = buildItem(
      id: 'stored-coat',
      type: ItemType.coat,
      lifecycle: LifecycleState.stored,
    );
    final storedSandals = buildItem(
      id: 'stored-sandals',
      type: ItemType.sandals,
      lifecycle: LifecycleState.stored,
    );
    final washingShorts = buildItem(
      id: 'washing',
      type: ItemType.shorts,
      lifecycle: LifecycleState.inLaundry,
    );
    final tee = buildItem(id: 'tee');
    final all = [shorts, coat, storedCoat, storedSandals, washingShorts, tee];

    List<String> ids(List<WardrobeItem> items) =>
        [for (final item in items) item.id.value];

    test('getting colder packs the summer away and brings the winter back', () {
      final plan = planSwap(all, SwapSeason.cold);
      expect(ids(plan.packAway), ['shorts']);
      expect(ids(plan.bringBack), ['stored-coat']);
    });

    test('getting warmer does the opposite', () {
      final plan = planSwap(all, SwapSeason.warm);
      expect(ids(plan.packAway), ['coat']);
      expect(ids(plan.bringBack), ['stored-sandals']);
    });

    test('nothing to do is an empty plan', () {
      expect(planSwap([tee], SwapSeason.cold).isEmpty, isTrue);
    });
  });
}
