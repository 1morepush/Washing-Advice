/// How the app moves, and that it stops moving when asked to.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/wardrobe/item_detail_screen.dart';
import 'package:washing_advice/features/wardrobe/widgets/item_card.dart';
import 'package:washing_advice/main.dart';
import 'package:washing_advice/widgets/item_thumbnail.dart';
import 'package:washing_advice/widgets/motion.dart';

import '../support/fixtures.dart';

void main() {
  Future<void> openApp(
    WidgetTester tester, {
    TargetPlatform platform = TargetPlatform.iOS,
  }) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repository = InMemoryWardrobeRepository();
    await repository.save(confidentItem(id: 'a', name: 'Blue jumper'));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          settingsStoreProvider.overrideWithValue(
            SettingsStore(await SharedPreferences.getInstance()),
          ),
          wardrobeRepositoryProvider.overrideWithValue(repository),
          outfitRepositoryProvider.overrideWithValue(
            InMemoryOutfitRepository(),
          ),
          eventLogProvider.overrideWithValue(InMemoryEventLog()),
          imageStoreProvider.overrideWithValue(MemoryImageStore()),
        ],
        child: const WashingAdviceApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  group('leaving a page on an iPhone', () {
    double pageLeft(WidgetTester tester) =>
        tester.getTopLeft(find.byType(ItemDetailScreen)).dx;

    Future<void> openGarment(WidgetTester tester) async {
      await tester.tap(find.text('Blue jumper').first);
      await tester.pumpAndSettle();
      expect(pageLeft(tester), 0);
    }

    testWidgets('the app\'s own Back slides it away', (tester) async {
      await openApp(tester);
      await openGarment(tester);

      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));

      expect(pageLeft(tester), inExclusiveRange(0, 400));
      await tester.pumpAndSettle();
      expect(find.byType(ItemDetailScreen), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('a browser back does not slide it a second time', (
      tester,
    ) async {
      await openApp(tester);
      await openGarment(tester);

      await tester.binding.handlePushRoute('/');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      // Gone at once, whether or not its route has finished leaving.
      final page = find.byType(ItemDetailScreen);
      if (page.evaluate().isNotEmpty) {
        expect(pageLeft(tester), greaterThanOrEqualTo(400));
      }
      expect(tester.getTopLeft(find.text('Wardrobe').first).dx, lessThan(40));
      await tester.pumpAndSettle();
      expect(page, findsNothing);
      // And the next page moves as usual again.
      await tester.pump(const Duration(seconds: 1));
      expect(BrowserBack.instance.value, isFalse);
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
  });

  testWidgets('a garment\'s picture travels from the wardrobe to its page', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Blue jumper').first);
    await tester.pump();
    // The page has the garment from its first frame, not a spinner.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.byWidgetPredicate(
        (w) => w is Hero && w.tag == 'garment-a',
        skipOffstage: false,
      ),
      findsNWidgets(2),
    );
    await tester.pumpAndSettle();
    expect(find.byType(ItemDetailScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a closed page is not left in the browser history', (
    tester,
  ) async {
    await openApp(tester);
    final told = <(String, bool)>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.navigation,
      (call) async {
        if (call.method == 'routeInformationUpdated') {
          final route = call.arguments as Map<Object?, Object?>;
          told.add((route['uri']! as String, route['replace']! as bool));
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.navigation,
        null,
      ),
    );

    await tester.tap(find.text('Blue jumper').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Laundry').last);
    await tester.pumpAndSettle();

    expect(told, [('/item/a', false), ('/', true), ('/laundry', false)]);
  });

  group('a picture that left the wardrobe is there again', () {
    final inWardrobe = find.descendant(
      of: find.byType(ItemCard),
      matching: find.byType(ItemThumbnail),
    );

    for (final (how, leave) in <(String, Future<void> Function(WidgetTester))>[
      ('Back', (tester) => tester.tap(find.byType(BackButton))),
      ('a browser back', (tester) => tester.binding.handlePushRoute('/')),
      (
        'a browser back before the page has finished opening',
        (tester) => tester.binding.handlePushRoute('/'),
      ),
      (
        'leaving for another place',
        (tester) async {
          await tester.binding.handlePushRoute('/laundry');
          await tester.pumpAndSettle();
          await tester.tap(find.text('Wardrobe').last);
        },
      ),
    ]) {
      testWidgets('after $how', (tester) async {
        await openApp(tester);
        // Twice: the second trip starts from whatever the first left behind.
        for (var trip = 0; trip < 2; trip++) {
          expect(inWardrobe.hitTestable(), findsOneWidget);
          await tester.tap(find.text('Blue jumper').first);
          if (how.contains('before')) {
            await tester.pump();
            await tester.pump(const Duration(milliseconds: 100));
          } else {
            await tester.pumpAndSettle();
          }
          await leave(tester);
          await tester.pumpAndSettle();
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          expect(find.byType(ItemDetailScreen), findsNothing);
          expect(inWardrobe.hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      });
    }
  });

  testWidgets('a garment opened from another place does not fly in', (
    tester,
  ) async {
    await openApp(tester);
    await tester.tap(find.text('Laundry').last);
    await tester.pumpAndSettle();
    final hero = find.byWidgetPredicate(
      (w) => w is HeroMode && !w.enabled,
      skipOffstage: false,
    );
    expect(hero, findsWidgets);
    GoRouter.of(tester.element(find.text('Laundry').last)).push('/item/a');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  group('Pressable', () {
    double scaleOf(WidgetTester tester) =>
        tester.widget<AnimatedScale>(find.byType(AnimatedScale)).scale;

    testWidgets('gives under a finger, and not under a scroll', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Pressable(
            child: GestureDetector(
              onTap: () => taps++,
              child: const ColoredBox(color: Colors.red),
            ),
          ),
        ),
      );
      var finger = await tester.startGesture(const Offset(100, 100));
      await tester.pump();
      expect(scaleOf(tester), lessThan(1));
      await finger.up();
      await tester.pump();
      expect(scaleOf(tester), 1);
      expect(taps, 1);

      finger = await tester.startGesture(const Offset(100, 100));
      await finger.moveBy(const Offset(0, 30));
      await tester.pump();
      expect(scaleOf(tester), 1);
      await finger.up();
      await tester.pumpAndSettle();
    });
  });

  group('Arrive', () {
    Future<void> show(WidgetTester tester, int trigger, {bool still = false}) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: Arrive(trigger: trigger, child: const Text('here')),
            ),
          ),
        );
    double opacity(WidgetTester tester) => tester
        .widgetList<FadeTransition>(
          find.ancestor(
            of: find.text('here'),
            matching: find.byType(FadeTransition),
          ),
        )
        .first
        .opacity
        .value;

    testWidgets('plays on a change, not on opening', (tester) async {
      await show(tester, 1);
      expect(opacity(tester), 1);
      await show(tester, 2);
      expect(opacity(tester), lessThan(1));
      await tester.pumpAndSettle();
      expect(opacity(tester), 1);
    });

    testWidgets('does not play under reduced motion', (tester) async {
      await show(tester, 1, still: true);
      await show(tester, 2, still: true);
      expect(opacity(tester), 1);
    });
  });
}
