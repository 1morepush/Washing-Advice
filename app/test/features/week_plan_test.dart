/// Planning the week: choosing, being warned, and wearing it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/features/plan/week_plan_providers.dart';

import '../support/history_harness.dart';

void main() {
  // A Sunday.
  const today = CalendarDate(2026, 3, 15);

  Future<HistoryHarness> dressed() async {
    final h = await HistoryHarness.create();
    await h.addGarment('tee', name: 'White tee');
    await h.addGarment('jeans', name: 'Blue jeans', type: ItemType.jeans);
    return h;
  }

  PlannedOutfit wearing(List<String> ids) =>
      PlannedOutfit(itemIds: [for (final id in ids) ItemId(id)]);

  testWidgets('an empty wardrobe is asked for clothes first', (tester) async {
    final h = await HistoryHarness.create();
    await h.open(tester, location: '/plan');
    expect(find.text('Nothing to plan with yet'), findsOneWidget);
  });

  testWidgets('an idea is put on a day and kept', (tester) async {
    final h = await dressed();
    await h.open(tester, location: '/plan', size: const Size(400, 1800));

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
    await tester.tap(find.text('Choose').at(1));
    await tester.pumpAndSettle();
    expect(find.text('Monday 16 March'), findsOneWidget);
    await tester.tap(find.text('White tee, Blue jeans').first);
    await tester.pumpAndSettle();

    final kept = SettingsStore(h.prefs).weekPlan;
    expect(kept.days.keys, [today.next]);
    expect(kept[today.next]!.itemIds.toSet(), {
      const ItemId('tee'),
      const ItemId('jeans'),
    });
    expect(find.text('Choose'), findsNWidgets(6));
  });

  testWidgets('a dirty garment is asked to be washed in time', (tester) async {
    final h = await dressed();
    await h.addGarment(
      'navy',
      name: 'Navy shirt',
      lifecycle: LifecycleState.inLaundry,
    );
    await SettingsStore(h.prefs).setWeekPlan(
      const WeekPlan().withDay(today.plusDays(4), wearing(['navy', 'jeans'])),
    );
    await h.open(tester, location: '/plan', size: const Size(400, 1800));
    expect(find.text('Wash Navy shirt by Wednesday.'), findsOneWidget);
  });

  testWidgets('wearing today records it, and Undo puts the plan back', (
    tester,
  ) async {
    final h = await dressed();
    await SettingsStore(
      h.prefs,
    ).setWeekPlan(const WeekPlan().withDay(today, wearing(['tee', 'jeans'])));
    await h.open(tester, location: '/plan', size: const Size(400, 1800));

    await tester.tap(find.text('I wore this'));
    await tester.pumpAndSettle();
    expect(await h.events.wears(), hasLength(2));
    expect(h.app.read(weekPlanProvider).isEmpty, isTrue);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(await h.events.wears(), isEmpty);
    expect(h.app.read(weekPlanProvider)[today], isNotNull);
  });

  testWidgets('a shirt planned already is not offered for another day', (
    tester,
  ) async {
    final h = await dressed();
    await SettingsStore(
      h.prefs,
    ).setWeekPlan(const WeekPlan().withDay(today, wearing(['tee', 'jeans'])));
    await h.open(tester, location: '/plan');
    expect(
      h.app.read(dayIdeasProvider((today.next, Occasion.everyday))),
      isEmpty,
    );
    expect(
      h.app.read(dayIdeasProvider((today, Occasion.everyday))),
      isNotEmpty,
    );
  });

  test('the plan is in a backup, a running wash is not', () async {
    final h = await HistoryHarness.create();
    final settings = SettingsStore(h.prefs);
    await settings.setWeekPlan(const WeekPlan().withDay(today, wearing(['a'])));
    await settings.setWashTimers([
      WashTimer(
        id: 't',
        startedAt: DateTime.utc(2026),
        runsFor: const Duration(hours: 1),
        itemIds: const [],
      ),
    ]);
    final saved = settings.portableSettings();
    expect(saved.keys, contains('weekPlan'));
    expect(saved.keys, isNot(contains('washTimers')));

    await settings.setWeekPlan(const WeekPlan());
    await settings.applyPortableSettings(saved, overwrite: false);
    expect(settings.weekPlan[today], isNotNull);
  });
}
