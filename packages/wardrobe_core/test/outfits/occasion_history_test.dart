import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  var next = 0;
  ItemWorn worn(String id, int day, {String? occasion, int hour = 9}) =>
      ItemWorn(
        id: EventId('e${next++}'),
        itemId: ItemId(id),
        occurredAt: DateTime.utc(2026, 9, day, hour),
        occasion: occasion,
      );

  OccasionHistory from(List<ItemWorn> wears) =>
      OccasionHistory.fromWears(wears, toLocal: (instant) => instant);

  const hoodie = ItemId('hoodie');

  group('what is learned', () {
    test('two days is a habit, one is not', () {
      final once = from([worn('hoodie', 1, occasion: 'work')]);
      expect(once.daysWorn(hoodie, Occasion.work), 1);
      expect(once.hasLearned(hoodie, Occasion.work), isFalse);

      final twice = from([
        worn('hoodie', 1, occasion: 'work'),
        worn('hoodie', 2, occasion: 'work'),
      ]);
      expect(twice.hasLearned(hoodie, Occasion.work), isTrue);
      expect(twice.learnedFor(hoodie), [Occasion.work]);
    });

    test('tapping twice in a day is one day', () {
      final history = from([
        worn('hoodie', 1, occasion: 'work'),
        worn('hoodie', 1, occasion: 'work', hour: 18),
      ]);
      expect(history.daysWorn(hoodie, Occasion.work), 1);
    });

    test('a day is the day where the person is', () {
      final wears = [
        worn('hoodie', 1, occasion: 'work', hour: 23),
        worn('hoodie', 2, occasion: 'work', hour: 1),
      ];
      expect(from(wears).daysWorn(hoodie, Occasion.work), 2);
      final west = OccasionHistory.fromWears(
        wears,
        toLocal: (instant) => instant.subtract(const Duration(hours: 5)),
      );
      expect(west.daysWorn(hoodie, Occasion.work), 1);
    });

    test('a wear that says nothing, or something unknown, teaches nothing', () {
      final history = from([
        worn('hoodie', 1),
        worn('hoodie', 2, occasion: 'moon landing'),
      ]);
      expect(history.isEmpty, isTrue);
    });
  });

  group('what it changes', () {
    WardrobeItem item(String id, ItemType type) => WardrobeItem(
          id: ItemId(id),
          name: id,
          type:
              Confident(type, confidence: 0.9, source: Provenance.aiInference),
          composition: Confident(
            FabricComposition(const {Fiber.cotton: 100}),
            confidence: 0.9,
            source: Provenance.tagScan,
          ),
          colors: Confident(
            ColorPalette([ItemColor.fromHex('#3C3F44')]),
            confidence: 0.9,
            source: Provenance.aiInference,
          ),
          care: const CareProfile.unknown(),
          usage: const UsageStats(timesWorn: 5),
          addedAt: DateTime.utc(2026),
          updatedAt: DateTime.utc(2026),
        );
    final clock = FixedClock(DateTime.utc(2026, 10));
    const work = OutfitRequest(
      occasion: Occasion.work,
      includeFootwear: false,
    );
    final hoodieAtWork = from([
      worn('hoodie', 1, occasion: 'work'),
      worn('hoodie', 2, occasion: 'work'),
      worn('hoodie', 3, occasion: 'work'),
    ]);

    test('a hoodie worn to work is offered for work, and says why', () {
      final wardrobe = [
        item('hoodie', ItemType.hoodie),
        item('chinos', ItemType.chinos),
      ];
      expect(OutfitBuilder(clock: clock).suggest(wardrobe, work), isEmpty);

      final learned = OutfitBuilder(clock: clock, occasions: hoodieAtWork)
          .suggest(wardrobe, work);
      expect(learned, hasLength(1));
      expect(
        learned.single.reasons,
        contains('You have worn hoodie for work on 3 days'),
      );
    });

    test('it does not leak into other occasions', () {
      final formal =
          OutfitBuilder(clock: clock, occasions: hoodieAtWork).suggest(
        [item('hoodie', ItemType.hoodie), item('trousers', ItemType.trousers)],
        const OutfitRequest(occasion: Occasion.formal, includeFootwear: false),
      );
      expect(formal, isEmpty);
    });

    test('of two equal shirts, the one that goes to work leads', () {
      final suggestions = OutfitBuilder(
        clock: clock,
        occasions: from([
          worn('b', 1, occasion: 'work'),
          worn('b', 2, occasion: 'work'),
        ]),
      ).suggest(
        [
          item('a', ItemType.dressShirt),
          item('b', ItemType.dressShirt),
          item('chinos', ItemType.chinos),
        ],
        work,
      );
      expect(suggestions.first.itemIds, contains(const ItemId('b')));
      // It suits work anyway, so there is nothing to explain.
      expect(suggestions.first.reasons.join(), isNot(contains('for work')));
    });

    test('a work trip packs it too', () {
      final trip = TripSpec(days: 3, occasions: const {Occasion.work});
      final wardrobe = [item('hoodie', ItemType.hoodie)];
      expect(const PackingPlanner().plan(wardrobe, trip).items, isEmpty);
      expect(
        PackingPlanner(occasions: hoodieAtWork).plan(wardrobe, trip).items,
        hasLength(1),
      );
    });
  });

  test('a calendar day knows what it was for, unless it was two things', () {
    final calendar = WearCalendar.fromEvents(
      [
        worn('shirt', 1, occasion: 'work'),
        worn('socks', 1),
        worn('shirt', 2, occasion: 'work'),
        worn('shorts', 2, occasion: 'active'),
        worn('tee', 3),
      ],
      toLocal: (instant) => instant,
    );
    expect(calendar.on(const CalendarDate(2026, 9, 1))!.occasion, 'work');
    expect(calendar.on(const CalendarDate(2026, 9, 2))!.occasion, isNull);
    expect(calendar.on(const CalendarDate(2026, 9, 3))!.occasion, isNull);
  });
}
