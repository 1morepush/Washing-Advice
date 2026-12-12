/// Seasonal swap: the screen that packs one season away and brings the other
/// back, and the Wardrobe card that offers it when the weather turns.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/features/wardrobe/seasonal_swap_screen.dart';
import 'package:washing_advice/features/wardrobe/swap_card.dart';

import '../support/fixtures.dart';

void main() {
  late InMemoryWardrobeRepository repository;

  setUp(() async {
    repository = InMemoryWardrobeRepository();
    await repository.save(
      confidentItem(id: 'shorts', name: 'Denim shorts', type: ItemType.shorts),
    );
    await repository.save(
      confidentItem(
        id: 'coat',
        name: 'Wool coat',
        type: ItemType.coat,
        lifecycle: LifecycleState.stored,
      ),
    );
    await repository.save(
      confidentItem(id: 'jeans', name: 'Jeans', type: ItemType.jeans),
    );
  });

  Future<LifecycleState> stateOf(String id) async =>
      (await repository.byId(ItemId(id)))!.lifecycle;

  Future<void> pump(WidgetTester tester, Widget child, {SwapSeason? season}) {
    tester.view.physicalSize = const Size(500, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      ProviderScope(
        overrides: [
          wardrobeRepositoryProvider.overrideWithValue(repository),
          eventLogProvider.overrideWithValue(InMemoryEventLog()),
          suggestedSwapSeasonProvider.overrideWithValue(season),
          swapCardSnoozedUntilProvider.overrideWith((ref) => null),
        ],
        child: MaterialApp(home: child),
      ),
    );
  }

  testWidgets('getting colder packs the shorts and brings the coat back', (
    tester,
  ) async {
    await pump(tester, const SeasonalSwapScreen(), season: SwapSeason.cold);
    await tester.pumpAndSettle();

    expect(find.text('Pack away (1)'), findsOneWidget);
    expect(find.text('Bring back (1)'), findsOneWidget);
    expect(find.text('Denim shorts'), findsOneWidget);
    expect(find.text('Wool coat'), findsOneWidget);
    // Jeans are for any weather and stay where they are.
    expect(find.text('Jeans'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('swap')));
    await tester.pumpAndSettle();

    expect(await stateOf('shorts'), LifecycleState.stored);
    expect(await stateOf('coat'), LifecycleState.active);
    expect(await stateOf('jeans'), LifecycleState.active);
  });

  testWidgets('an unticked garment stays where it is', (tester) async {
    await pump(tester, const SeasonalSwapScreen(), season: SwapSeason.cold);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Denim shorts'));
    await tester.pumpAndSettle();
    expect(find.text('Swap 1 thing'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('swap')));
    await tester.pumpAndSettle();

    expect(await stateOf('shorts'), LifecycleState.active);
    expect(await stateOf('coat'), LifecycleState.active);
  });

  testWidgets('the direction can be switched by hand', (tester) async {
    await pump(tester, const SeasonalSwapScreen(), season: SwapSeason.cold);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Getting warmer'));
    await tester.pumpAndSettle();

    // Nothing warm is packed away and nothing cold is out.
    expect(find.textContaining('Nothing to swap'), findsOneWidget);
  });

  test('without a forecast the time of year decides', () {
    expect(defaultSwapSeason(null, DateTime(2026, 11, 2)), SwapSeason.cold);
    expect(defaultSwapSeason(null, DateTime(2026, 4, 2)), SwapSeason.warm);
    expect(
      defaultSwapSeason(SwapSeason.warm, DateTime(2026, 11, 2)),
      SwapSeason.warm,
    );
  });

  group('the Wardrobe card', () {
    testWidgets('shows when the weather has turned and there is a swap', (
      tester,
    ) async {
      await pump(
        tester,
        const Scaffold(body: SwapCard()),
        season: SwapSeason.cold,
      );
      await tester.pumpAndSettle();

      expect(find.text('It is getting colder'), findsOneWidget);
    });

    testWidgets('stays away between the seasons', (tester) async {
      await pump(tester, const Scaffold(body: SwapCard()));
      await tester.pumpAndSettle();

      expect(find.byType(FilledButton), findsNothing);
    });

    testWidgets('stays away when there is nothing to swap', (tester) async {
      // Warmer: no cold garment is out and no warm one is packed.
      await pump(
        tester,
        const Scaffold(body: SwapCard()),
        season: SwapSeason.warm,
      );
      await tester.pumpAndSettle();

      expect(find.byType(FilledButton), findsNothing);
    });
  });
}
