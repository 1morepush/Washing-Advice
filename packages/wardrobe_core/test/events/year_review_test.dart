import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  var next = 0;
  ItemWorn wore(String id, DateTime at) => ItemWorn(
        id: EventId('e${next++}'),
        itemId: ItemId(id),
        occurredAt: at,
      );

  final now = DateTime.utc(2026, 12, 23, 12);

  YearReview review(
    List<ItemWorn> wears,
    List<WardrobeItem> items, {
    int year = 2026,
  }) =>
      reviewYear(
        year,
        wears: wears,
        items: items,
        now: now,
        toLocal: (instant) => instant,
      );

  test('counts the year, and only the year', () {
    final result = review(
      [
        wore('tee', DateTime.utc(2025, 12, 31)),
        wore('tee', DateTime.utc(2026, 6, 1)),
        wore('tee', DateTime.utc(2026, 6, 2)),
        wore('jeans', DateTime.utc(2026, 6, 2)),
        wore('tee', DateTime.utc(2026, 7, 2)),
      ],
      [
        buildItem(id: 'tee', colors: [Colors.navy]),
        buildItem(id: 'jeans', type: ItemType.jeans),
      ],
    );
    expect(result.wears, 4);
    expect(result.daysLogged, 3);
    expect(result.garmentsWorn, 2);
    expect(result.mostWorn!.id.value, 'tee');
    expect(result.topWorn.single.wears, 3);
    expect(result.busiestMonth, 6);
    expect(result.favoriteColor!.family, ColorFamily.navy);
    expect(result.favoriteColor!.share, 0.75);
  });

  test('two taps in a day are one wear', () {
    final result = review(
      [
        wore('tee', DateTime.utc(2026, 6, 1, 8)),
        wore('tee', DateTime.utc(2026, 6, 1, 20)),
      ],
      [buildItem(id: 'tee')],
    );
    expect(result.wears, 1);
    expect(result.mostWorn, isNull);
  });

  test('best value is the lowest cost per wear', () {
    PurchaseInfo price(int minor) =>
        PurchaseInfo(priceMinorUnits: minor, currencyCode: 'USD');
    final result = review(
      [
        wore('cheap', DateTime.utc(2026, 6)),
        wore('dear', DateTime.utc(2026, 6)),
        wore('free', DateTime.utc(2026, 6)),
      ],
      [
        buildItem(id: 'cheap', purchase: price(2000)),
        buildItem(id: 'dear', purchase: price(20000)),
        buildItem(id: 'free'),
      ],
    );
    expect(result.bestValue!.id.value, 'cheap');
  });

  test('forgotten is owned, settled and unworn, and never a towel', () {
    final result = review(
      [wore('tee', DateTime.utc(2026, 6))],
      [
        buildItem(id: 'tee'),
        buildItem(id: 'coat', type: ItemType.coat),
        buildItem(id: 'towel', type: ItemType.bathTowel),
        buildItem(id: 'sold', lifecycle: LifecycleState.sold),
      ],
    );
    expect(result.forgotten.map((i) => i.id.value), ['coat']);
    // Added in March 2026, so 2025 could not have forgotten it.
    expect(review(const [], [buildItem()], year: 2025).forgotten, isEmpty);
  });

  test('an empty year is empty', () {
    expect(review(const [], const []).isEmpty, isTrue);
  });

  test('the years there are, newest first', () {
    expect(
      yearsWorn(
        [
          wore('a', DateTime.utc(2024, 5)),
          wore('a', DateTime.utc(2026, 5)),
          wore('a', DateTime.utc(2024, 6)),
        ],
        toLocal: (instant) => instant,
      ),
      [2026, 2024],
    );
  });
}
