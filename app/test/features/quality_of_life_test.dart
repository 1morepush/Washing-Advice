/// The small things that save a tap: Today, changing several garments at once,
/// saved filters, being told the drawer is emptying, and putting away.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/features/laundry/wash_nudge_card.dart';
import 'package:washing_advice/features/today/today_screen.dart';
import 'package:washing_advice/features/wardrobe/saved_filters.dart';

import '../support/history_harness.dart';

void main() {
  // A Sunday.
  const today = CalendarDate(2026, 3, 15);
  const tall = Size(420, 1800);

  Future<HistoryHarness> dressed() async {
    final h = await HistoryHarness.create();
    await h.addGarment('tee', name: 'White tee');
    await h.addGarment('jeans', name: 'Blue jeans', type: ItemType.jeans);
    return h;
  }

  Future<LifecycleState> where(HistoryHarness h, String id) async =>
      (await h.wardrobe.byId(ItemId(id)))!.lifecycle;

  group('Today', () {
    testWidgets('with nothing owned, asks for clothes', (tester) async {
      final h = await HistoryHarness.create();
      await h.open(tester, location: '/today');
      expect(find.text('Nothing to wear yet'), findsOneWidget);
    });

    testWidgets('offers an idea, and wearing it shows it as worn', (
      tester,
    ) async {
      final h = await dressed();
      await h.open(tester, location: '/today', size: tall);
      expect(find.byType(TodayScreen), findsOneWidget);
      expect(find.text('An idea for today'), findsOneWidget);

      await tester.tap(find.text("I'm wearing this"));
      await tester.pumpAndSettle();

      expect(find.text('You are wearing'), findsOneWidget);
      expect(find.text('An idea for today'), findsNothing);
      expect(await where(h, 'tee'), LifecycleState.inLaundry);
      expect(await where(h, 'jeans'), LifecycleState.active);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('An idea for today'), findsOneWidget);
    });

    testWidgets('the plan comes before an idea', (tester) async {
      final h = await dressed();
      await SettingsStore(h.prefs).setWeekPlan(
        const WeekPlan().withDay(
          today,
          PlannedOutfit(
            itemIds: const [ItemId('tee'), ItemId('jeans')],
            name: 'Sunday best',
          ),
        ),
      );
      await h.open(tester, location: '/today', size: tall);
      expect(find.text('Sunday best'), findsOneWidget);
      await tester.tap(find.text("I'm wearing this"));
      await tester.pumpAndSettle();
      expect(await h.events.wears(), hasLength(2));
    });

    testWidgets('what is dry can be put away from here', (tester) async {
      final h = await dressed();
      await h.addGarment(
        'shirt',
        name: 'Dry shirt',
        lifecycle: LifecycleState.beingDried,
      );
      await h.addGarment(
        'hoodie',
        name: 'Damp hoodie',
        type: ItemType.hoodie,
        lifecycle: LifecycleState.beingDried,
      );
      await h.open(tester, location: '/today', size: tall);
      expect(find.text('2 drying'), findsOneWidget);

      await tester.tap(find.text('Put away'));
      await tester.pumpAndSettle();
      expect(find.text('Put away all 2'), findsOneWidget);
      await tester.tap(find.text('Damp hoodie'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Put it away'));
      await tester.pumpAndSettle();

      expect(await where(h, 'shirt'), LifecycleState.active);
      expect(await where(h, 'hoodie'), LifecycleState.beingDried);
    });

    testWidgets('fits a narrow phone with large words', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final h = await dressed();
      await h.addGarment(
        'shirt',
        name: 'A shirt with quite a long name to it',
        lifecycle: LifecycleState.beingDried,
      );
      await h.open(tester, location: '/today', size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('a day that was missed', () {
    testWidgets('is added from its own page in the calendar', (tester) async {
      final h = await dressed();
      await h.open(tester, location: '/calendar/2026-03-10', size: tall);
      await tester.tap(find.text('Add what you wore'));
      await tester.pumpAndSettle();
      expect(find.text('Tuesday 10 March'), findsOneWidget);

      await tester.tap(find.text('Blue jeans'));
      await tester.pumpAndSettle();
      expect(find.text('Blue jeans · wear 1 of 6'), findsOneWidget);
      await tester.tap(find.text('Log 1 as worn'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Worn on Tuesday 10 March.'), findsOneWidget);
      final worn = (await h.events.wears()).whereType<ItemWorn>().single;
      expect(CalendarDate.of(worn.occurredAt), const CalendarDate(2026, 3, 10));
    });

    testWidgets('a day still to come has nothing to add', (tester) async {
      final h = await dressed();
      await h.open(tester, location: '/calendar/2026-03-20');
      expect(find.text('Add what you wore'), findsNothing);
    });
  });

  group('several at once', () {
    Future<HistoryHarness> picked(WidgetTester tester) async {
      final h = await dressed();
      await h.open(tester, location: '/', size: tall);
      await tester.longPress(find.text('White tee'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blue jeans'));
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      return h;
    }

    Future<List<WardrobeItem>> stored(HistoryHarness h) =>
        h.wardrobe.byIds(const [ItemId('tee'), ItemId('jeans')]);

    testWidgets('a season is set on both, and Undo puts it back', (
      tester,
    ) async {
      final h = await picked(tester);
      await tester.tap(find.text('Set the season'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(Season.winter.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set'));
      await tester.pumpAndSettle();

      expect(
        [for (final i in await stored(h)) i.seasons],
        [
          {Season.winter},
          {Season.winter},
        ],
      );
      // The selection has done its job.
      expect(find.text('2 selected'), findsNothing);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(
        [for (final i in await stored(h)) i.seasons],
        [<Season>{}, <Season>{}],
      );
    });

    testWidgets('a brand and a favorite', (tester) async {
      final h = await picked(tester);
      await tester.tap(find.text('Set the brand'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Uniqlo');
      await tester.tap(find.text('Set'));
      await tester.pumpAndSettle();
      expect({for (final i in await stored(h)) i.brand?.value}, {'Uniqlo'});
    });

    testWidgets('both are packed away', (tester) async {
      final h = await picked(tester);
      await tester.tap(find.text('Pack away'));
      await tester.pumpAndSettle();
      expect(
        {for (final i in await stored(h)) i.lifecycle},
        {LifecycleState.stored},
      );
      expect(find.text('2 garments packed away.'), findsOneWidget);
    });

    testWidgets('deleting asks first', (tester) async {
      final h = await picked(tester);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await stored(h), hasLength(2));
      expect(find.text('2 selected'), findsOneWidget);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete 2'));
      await tester.pumpAndSettle();
      expect(await h.wardrobe.query(const WardrobeQuery.owned()), isEmpty);
    });
  });

  group('a saved filter', () {
    testWidgets('is one tap on the Wardrobe, and survives a restart', (
      tester,
    ) async {
      final h = await dressed();
      await h.open(tester, location: '/', size: tall);
      await tester.tap(find.byTooltip('Filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'Bottoms'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Save this filter'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Denim');
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pumpAndSettle();

      expect(find.widgetWithText(ChoiceChip, 'Denim'), findsOneWidget);
      expect(find.text('White tee'), findsNothing);
      // Tapped again, everything is back.
      await tester.tap(find.widgetWithText(ChoiceChip, 'Denim'));
      await tester.pumpAndSettle();
      expect(find.text('White tee'), findsOneWidget);

      final kept = SettingsStore(h.prefs).savedFilters.single;
      expect(kept.name, 'Denim');
      expect(kept.query.categories, {ItemCategory.bottom});
    });

    testWidgets('can be let go of', (tester) async {
      final h = await dressed();
      await SettingsStore(h.prefs).setSavedFilters(const [
        SavedFilter(
          name: 'Denim',
          query: WardrobeQuery(categories: {ItemCategory.bottom}),
        ),
      ]);
      await h.open(tester, location: '/', size: tall);
      await tester.tap(find.byTooltip('Filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Delete Denim'));
      await tester.pumpAndSettle();
      expect(h.app.read(savedFiltersProvider), isEmpty);
      expect(SettingsStore(h.prefs).savedFilters, isEmpty);
    });

    testWidgets('"Clean now" hides what is in the wash', (tester) async {
      final h = await dressed();
      await h.addGarment(
        'dirty',
        name: 'Dirty shirt',
        lifecycle: LifecycleState.inLaundry,
      );
      await h.open(tester, location: '/', size: tall);
      expect(find.text('Dirty shirt'), findsOneWidget);
      h.app.read(wardrobeQueryProvider.notifier).state = const WardrobeQuery(
        lifecycleStates: {LifecycleState.active},
      );
      await tester.pumpAndSettle();
      expect(find.text('Dirty shirt'), findsNothing);
      // Something is on, so the filter button says so.
      expect(find.widgetWithText(Badge, '1'), findsOneWidget);
    });

    test('travels in a backup', () async {
      final h = await HistoryHarness.create();
      final settings = SettingsStore(h.prefs);
      const filter = SavedFilter(
        name: 'Gym',
        query: WardrobeQuery(categories: {ItemCategory.activewear}),
      );
      await settings.setSavedFilters([filter]);
      final backup = settings.portableSettings();
      await settings.setSavedFilters(const []);
      await settings.applyPortableSettings(backup, overwrite: true);
      expect(settings.savedFilters, [filter]);
    });

    test('is named after what it asks for', () {
      expect(
        describeFilter(
          const WardrobeQuery(
            categories: {ItemCategory.top},
            seasons: {Season.winter},
            lifecycleStates: {LifecycleState.active},
          ),
        ),
        'Clean tops winter',
      );
      expect(describeFilter(const WardrobeQuery()), 'My filter');
    });
  });

  group('running low', () {
    Future<HistoryHarness> short() async {
      final h = await HistoryHarness.create();
      for (var i = 0; i < 6; i++) {
        await h.addGarment(
          'tee$i',
          name: 'Tee $i',
          lifecycle: i < 2 ? LifecycleState.active : LifecycleState.inLaundry,
        );
      }
      return h;
    }

    testWidgets('is said on Today, and "Not now" is remembered', (
      tester,
    ) async {
      final h = await short();
      await h.open(tester, location: '/today', size: tall);
      expect(find.text('Down to 2 clean T-shirts'), findsOneWidget);
      expect(find.text('4 in the basket.'), findsOneWidget);

      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(find.text('Down to 2 clean T-shirts'), findsNothing);
      expect(SettingsStore(h.prefs).washNudgesSnoozed.keys, ['low:tShirt']);
    });

    test('is put in words', () {
      expect(
        nudgeWords(
          const RunningLow(type: ItemType.socks, clean: 0, inBasket: 6),
        ).$1,
        'No clean socks left',
      );
      expect(
        nudgeWords(
          const RunningLow(type: ItemType.socks, clean: 1, inBasket: 6),
        ).$1,
        'Down to your last clean pair of socks',
      );
    });
  });

  group('how often it is washed', () {
    testWidgets('is shown on the garment, and can be changed', (tester) async {
      final h = await dressed();
      await h.open(
        tester,
        location: '/item/jeans',
        size: const Size(420, 3200),
      );
      expect(find.text('After 6 wears'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Change'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, '2'));
      await tester.pumpAndSettle();
      expect(find.text('After 2 wears'), findsOneWidget);
      expect(
        (await h.wardrobe.byId(const ItemId('jeans')))!.wearsBeforeWash,
        2,
      );
    });
  });
}
