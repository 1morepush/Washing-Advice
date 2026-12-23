/// The mending pile: listed, explained, mended and undone.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/history_harness.dart';

void main() {
  Future<HistoryHarness> torn({
    LifecycleState lifecycle = LifecycleState.active,
    List<WearType> types = const [WearType.brokenFastener],
  }) async {
    final h = await HistoryHarness.create();
    final item = await h.addGarment(
      'shirt',
      name: 'Oxford shirt',
      lifecycle: lifecycle,
    );
    await h.wardrobe.save(
      item.copyWith(
        condition: ConditionAssessment([
          for (final type in types)
            WearObservation(
              type: type,
              severity: WearSeverity.moderate,
              observedAt: DateTime.utc(2026, 3),
              note: 'second from the top',
            ),
        ]),
      ),
    );
    return h;
  }

  Future<WardrobeItem> shirt(HistoryHarness h) async =>
      (await h.wardrobe.liveById(const ItemId('shirt')))!;

  testWidgets('nothing broken is said kindly', (tester) async {
    final h = await HistoryHarness.create();
    await h.addGarment('tee');
    await h.open(tester, location: '/repairs');
    expect(find.text('Nothing to mend'), findsOneWidget);
  });

  testWidgets('a job says how, and Mended can be undone', (tester) async {
    final h = await torn();
    await h.open(tester, location: '/repairs', size: const Size(400, 1400));
    expect(find.text('Fix the button or zip'), findsOneWidget);
    expect(find.text('“second from the top”'), findsOneWidget);

    expect(find.textContaining('You need:'), findsNothing);
    await tester.tap(find.text('How to fix it'));
    await tester.pumpAndSettle();
    expect(find.textContaining('You need:'), findsOneWidget);

    await tester.tap(find.text('Mended'));
    await tester.pumpAndSettle();
    expect(find.text('Nothing to mend'), findsOneWidget);
    expect((await shirt(h)).condition.observations, isEmpty);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Fix the button or zip'), findsOneWidget);
    expect((await shirt(h)).condition.observations, hasLength(1));
  });

  testWidgets('set aside, it returns only when the last job is done', (
    tester,
  ) async {
    final h = await torn(types: [WearType.brokenFastener, WearType.looseSeam]);
    await h.open(tester, location: '/repairs', size: const Size(400, 1400));
    await tester.tap(find.text('Set aside').first);
    await tester.pumpAndSettle();
    expect((await shirt(h)).lifecycle, LifecycleState.beingRepaired);

    await tester.tap(find.text('Mended').first);
    await tester.pumpAndSettle();
    expect((await shirt(h)).lifecycle, LifecycleState.beingRepaired);
    await tester.tap(find.text('Mended').first);
    await tester.pumpAndSettle();
    expect((await shirt(h)).lifecycle, LifecycleState.active);
  });

  testWidgets('set aside with no reason on record is still listed', (
    tester,
  ) async {
    final h = await torn(
      lifecycle: LifecycleState.beingRepaired,
      types: const [],
    );
    await h.open(tester, location: '/repairs');
    expect(find.text('Set aside to be mended'), findsOneWidget);
    await tester.tap(find.text('Mended'));
    await tester.pumpAndSettle();
    expect((await shirt(h)).lifecycle, LifecycleState.active);
  });
}
