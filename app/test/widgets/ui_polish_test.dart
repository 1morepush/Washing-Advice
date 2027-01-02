/// Targeted checks for the UI and motion polish pass:
///  * extended motion primitives respect reduced motion and never block input;
///  * state views scroll cleanly at 200% text on a short 320 dp phone;
///  * `ScanPrompt` and `ItemCard` corner badges meet WCAG contrast in Light,
///    Dark and AMOLED;
///  * polished screens lay out without overflow at 320 dp and 200% text.
library;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/core/theme.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/calendar/calendar_screen.dart';
import 'package:washing_advice/features/insights/insights_screen.dart';
import 'package:washing_advice/features/laundry/laundry_screen.dart';
import 'package:washing_advice/features/laundry/worn_today_screen.dart';
import 'package:washing_advice/features/outfits/outfits_screen.dart';
import 'package:washing_advice/features/packing/packing_screen.dart';
import 'package:washing_advice/features/repairs/repairs_screen.dart';
import 'package:washing_advice/features/today/today_screen.dart';
import 'package:washing_advice/features/wardrobe/item_detail_screen.dart';
import 'package:washing_advice/features/wardrobe/wardrobe_screen.dart';
import 'package:washing_advice/features/wardrobe/widgets/item_card.dart';
import 'package:washing_advice/widgets/motion.dart';
import 'package:washing_advice/widgets/rinse_kit.dart';
import 'package:washing_advice/widgets/state_view.dart';

import '../support/contrast.dart';
import '../support/fixtures.dart';

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final loader = FontLoader(rinseFontFamily);
    for (final file in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      loader.addFont(rootBundle.load('assets/fonts/Nunito-$file.ttf'));
    }
    await loader.load();
  });

  group('motion extensions', () {
    testWidgets(
      'Pressable responds gently to hover and respects reduced motion',
      (tester) async {
        double scaleOf() =>
            tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: Center(
                child: Pressable(child: SizedBox(width: 120, height: 60)),
              ),
            ),
          ),
        );
        final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
        await mouse.addPointer(location: Offset.zero);
        await mouse.moveTo(tester.getCenter(find.byType(Pressable)));
        await tester.pump();
        expect(scaleOf(), greaterThan(1.0));
        await mouse.moveTo(Offset.zero);
        await tester.pump();
        expect(scaleOf(), 1.0);
        await mouse.removePointer();

        // Reduced motion keeps scale strictly at 1.0 on hover.
        await tester.pumpWidget(
          const MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: true),
              child: Scaffold(
                body: Center(
                  child: Pressable(child: SizedBox(width: 120, height: 60)),
                ),
              ),
            ),
          ),
        );
        final mouse2 = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
        );
        await mouse2.addPointer(location: Offset.zero);
        await mouse2.moveTo(tester.getCenter(find.byType(Pressable)));
        await tester.pump();
        expect(scaleOf(), 1.0);
        await mouse2.removePointer();
      },
    );

    testWidgets('Reveal animates once and is instant under reduced motion', (
      tester,
    ) async {
      double opacity() => tester
          .widgetList<FadeTransition>(
            find.ancestor(
              of: find.text('step'),
              matching: find.byType(FadeTransition),
            ),
          )
          .first
          .opacity
          .value;

      await tester.pumpWidget(
        const MaterialApp(home: Reveal(child: Text('step'))),
      );
      expect(opacity(), lessThan(1.0));
      await tester.pumpAndSettle();
      expect(opacity(), 1.0);

      // Rebuilding keeps opacity settled at 1.
      await tester.pumpWidget(
        const MaterialApp(home: Reveal(child: Text('step'))),
      );
      expect(opacity(), 1.0);

      // Under reduced motion it opens at full opacity immediately.
      await tester.pumpWidget(
        const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: Reveal(child: Text('step')),
          ),
        ),
      );
      expect(opacity(), 1.0);
    });

    testWidgets('ContentSwitch snaps under reduced motion', (tester) async {
      Widget build(bool loaded) => MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: ContentSwitch(
            child: loaded
                ? const Text('loaded', key: ValueKey('data'))
                : const Text('loading', key: ValueKey('loading')),
          ),
        ),
      );
      await tester.pumpWidget(build(false));
      await tester.pumpWidget(build(true));
      await tester.pump();
      expect(find.text('loaded'), findsOneWidget);
      expect(find.text('loading'), findsNothing);
    });

    testWidgets('SmoothExpand reveals and hides content cleanly', (
      tester,
    ) async {
      Widget build(bool open, {bool still = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Scaffold(
            body: SmoothExpand(expanded: open, child: const Text('details')),
          ),
        ),
      );
      await tester.pumpWidget(build(false));
      expect(find.text('details'), findsNothing);

      await tester.pumpWidget(build(true));
      await tester.pumpAndSettle();
      expect(find.text('details'), findsOneWidget);

      await tester.pumpWidget(build(false, still: true));
      await tester.pump();
      expect(find.text('details'), findsNothing);
    });
  });

  group('shared Rinse helpers', () {
    testWidgets(
      'ReadableBody constrains wide screens without clipping narrow',
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 1200,
                child: ReadableBody(
                  maxWidth: 760,
                  child: SizedBox(width: double.infinity, height: 100),
                ),
              ),
            ),
          ),
        );
        expect(
          tester.getSize(find.byType(SizedBox).last).width,
          lessThanOrEqualTo(760),
        );
      },
    );

    testWidgets('FadedEdges renders horizontal scroller with fade hint', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 200,
              child: FadedEdges(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (var i = 0; i < 6; i++)
                        const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: SizedBox(width: 80, height: 40),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(ShaderMask), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('EmptyView scrolls at 200% text on a short 320 dp screen', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 420);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2.0)),
            child: child!,
          ),
          home: Scaffold(
            body: EmptyView(
              icon: Icons.inbox_outlined,
              title: 'Nothing logged yet',
              message:
                  'A longer explanation that easily exceeds a short screen '
                  'once text scaling reaches two hundred percent.',
              action: FilledButton(
                onPressed: () {},
                child: const Text('Get started'),
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.byType(SingleChildScrollView), findsOneWidget);
    });
  });

  group('contrast in Light, Dark and AMOLED', () {
    for (final (name, theme) in [
      ('Light', AppTheme.light()),
      ('Dark', AppTheme.dark()),
      ('AMOLED', AppTheme.amoled()),
    ]) {
      testWidgets('ItemDetail ScanPrompt button stands out in $name', (
        tester,
      ) async {
        final repo = InMemoryWardrobeRepository();
        await repo.save(
          guessedItem(
            id: 'wool',
            name: 'Merino jumper',
            type: ItemType.sweater,
            composition: const {Fiber.wool: 100},
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              wardrobeRepositoryProvider.overrideWithValue(repo),
              eventLogProvider.overrideWithValue(InMemoryEventLog()),
              imageStoreProvider.overrideWithValue(MemoryImageStore()),
            ],
            child: MaterialApp(
              theme: theme,
              home: const ItemDetailScreen(id: ItemId('wool')),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final scheme = theme.colorScheme;
        final scanBtn = find.widgetWithText(FilledButton, 'Scan the label');
        expect(scanBtn, findsOneWidget);
        final style = tester.widget<FilledButton>(scanBtn).style!;
        final bg = style.backgroundColor!.resolve({})!;
        final fg = style.foregroundColor!.resolve({})!;
        expect(
          contrastBetween(bg, scheme.tertiaryContainer),
          greaterThanOrEqualTo(3.0),
          reason: '$name button surface vs warning card',
        );
        expect(
          contrastBetween(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$name button label vs button surface',
        );
      });

      testWidgets(
        'ItemCard corner badges sit on a high-contrast pill in $name',
        (tester) async {
          final item = guessedItem(
            id: 'fav',
            name: 'Navy hoodie',
            type: ItemType.hoodie,
          ).copyWith(isFavorite: true);
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                imageStoreProvider.overrideWithValue(MemoryImageStore()),
              ],
              child: MaterialApp(
                theme: theme,
                home: Scaffold(
                  body: SizedBox(
                    width: 140,
                    height: 220,
                    child: ItemCard(item: item),
                  ),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();

          final scheme = theme.colorScheme;
          final pill = scheme.surfaceContainerLowest;
          expect(
            contrastBetween(scheme.tertiary, pill),
            greaterThanOrEqualTo(4.5),
            reason: '$name scan icon vs pill',
          );
          expect(
            contrastBetween(theme.extension<RinseShape>()!.textAccent, pill),
            greaterThanOrEqualTo(4.5),
            reason: '$name favorite star vs pill',
          );
          expect(
            find.byWidgetPredicate(
              (w) => w is Semantics && w.properties.label == 'Favorite',
            ),
            findsOneWidget,
          );
          expect(
            find.byWidgetPredicate(
              (w) =>
                  w is Semantics &&
                  w.properties.label == 'Needs care label scan',
            ),
            findsOneWidget,
          );
        },
      );
    }
  });

  group('320 dp at 200% text size', () {
    Future<void> pumpLarge(WidgetTester tester, Widget screen) async {
      tester.view.physicalSize = const Size(320, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      SharedPreferences.setMockInitialValues({});
      final settings = SettingsStore(await SharedPreferences.getInstance());
      final repo = InMemoryWardrobeRepository();
      await repo.saveAll([
        confidentItem(
          id: 'tee',
          name: 'White cotton crew-neck tee',
        ).copyWith(lifecycle: LifecycleState.inLaundry),
        confidentItem(
          id: 'jeans',
          name: 'Selvedge jeans',
          type: ItemType.jeans,
        ),
        confidentItem(
          id: 'jacket',
          name: 'Olive field jacket',
          type: ItemType.jacket,
        ).copyWith(
          condition: ConditionAssessment([
            WearObservation(
              type: WearType.brokenFastener,
              severity: WearSeverity.moderate,
              observedAt: DateTime.utc(2026, 12, 1),
            ),
          ]),
        ),
      ]);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            settingsStoreProvider.overrideWithValue(settings),
            wardrobeRepositoryProvider.overrideWithValue(repo),
            eventLogProvider.overrideWithValue(InMemoryEventLog()),
            outfitRepositoryProvider.overrideWithValue(
              InMemoryOutfitRepository(),
            ),
            imageStoreProvider.overrideWithValue(MemoryImageStore()),
            washerBrandProvider.overrideWith((ref) => null),
            dryerBrandProvider.overrideWith((ref) => null),
            customWasherProvider.overrideWith((ref) => null),
            customDryerProvider.overrideWith((ref) => null),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            home: screen,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2.0)),
              child: child!,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final (name, screen) in <(String, Widget)>[
      ('Wardrobe', const WardrobeScreen()),
      ('Today', const TodayScreen()),
      ('Laundry', const LaundryScreen()),
      ('Worn today', const WornTodayScreen()),
      ('Outfits', const OutfitsScreen()),
      ('Insights', const InsightsScreen()),
      ('Packing', const PackingScreen()),
      ('Calendar', const CalendarScreen()),
      ('Repairs', const RepairsScreen()),
      ('Item detail', const ItemDetailScreen(id: ItemId('jacket'))),
    ]) {
      testWidgets('$name fits without overflow at 320 dp, 200% text', (
        tester,
      ) async {
        await pumpLarge(tester, screen);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
