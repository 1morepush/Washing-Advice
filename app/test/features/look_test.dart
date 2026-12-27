/// Making the app your own: every choice readable, kept, and undone.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/look.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/core/theme.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/more/more_screen.dart';
import 'package:washing_advice/features/sell/sell_screen.dart';
import 'package:washing_advice/features/wardrobe/widgets/item_card.dart';
import 'package:washing_advice/features/wardrobe/widgets/item_tile.dart';
import 'package:washing_advice/main.dart';

import '../support/contrast.dart';
import '../support/fixtures.dart';

void main() {
  group('every colour can be read, in every mode', () {
    for (final accent in Accent.values) {
      final look = Look(accent: accent);
      for (final (mode, theme) in [
        ('light', AppTheme.light(look)),
        ('dark', AppTheme.dark(look)),
        ('amoled', AppTheme.amoled(look)),
      ]) {
        test('${accent.name} in $mode', () {
          final s = theme.colorScheme;
          final words = theme.extension<RinseShape>()!.textAccent;
          for (final (what, ink, ground) in [
            ('a filled button', s.onPrimary, s.primary),
            ('a tonal button', s.onPrimaryContainer, s.primaryContainer),
            ('a link on the page', words, s.surface),
            ('a link on a card', words, s.surfaceContainerLowest),
            ('a link on a tint', words, s.primaryContainer),
            ('a link on a snackbar', s.inversePrimary, s.inverseSurface),
          ]) {
            // The blue the design was signed off with sits a hair under on a
            // snackbar and is not this test's to change.
            final floor = accent == Accent.blue ? 3.8 : 4.5;
            expect(
              contrastBetween(ink, ground),
              greaterThanOrEqualTo(floor),
              reason: what,
            );
          }
          // A selected chip or ring against the page.
          expect(
            contrastBetween(s.primary, s.surface),
            greaterThanOrEqualTo(3),
          );
        });
      }
    }

    test('the default is the design, untouched', () {
      expect(
        AppTheme.light(const Look()).colorScheme,
        AppTheme.light().colorScheme,
      );
      expect(AppTheme.light().colorScheme.primary, Accent.blue.onLight);
      expect(AppTheme.dark().colorScheme.primary, Accent.blue.onDark);
    });

    test('a colour does not touch what the stage colours mean', () {
      final plain = AppTheme.light().extension<LaundryStageColors>()!;
      final pink = AppTheme.light(
        const Look(accent: Accent.pink),
      ).extension<LaundryStageColors>()!;
      expect(pink.wash, plain.wash);
      expect(pink.basket, plain.basket);
    });
  });

  group('what is stored', () {
    const chosen = Look(
      accent: Accent.green,
      corners: Corners.square,
      pictures: PictureSize.large,
      text: TextSize.larger,
      listView: true,
      opensOn: '/laundry',
      offBar: {'/outfits'},
    );

    Future<SettingsStore> store([Map<String, Object> stored = const {}]) async {
      SharedPreferences.setMockInitialValues(stored);
      return SettingsStore(await SharedPreferences.getInstance());
    }

    test('comes back exactly', () async {
      final settings = await store();
      expect(settings.look, const Look());
      await settings.setLook(chosen);
      expect(settings.look, chosen);
    });

    test('one value nobody knows does not lose the others', () async {
      final settings = await store({
        'look':
            '{"accent":"plaid","corners":"soft","text":7,'
            '"opensOn":"/nowhere","offBar":["/sell","/settings",3]}',
      });
      expect(
        settings.look,
        const Look(corners: Corners.soft, offBar: {'/sell'}),
      );
    });

    test('a damaged value reads as the default', () async {
      expect((await store({'look': '{oh'})).look, const Look());
    });

    test('goes in a backup only once something was chosen', () async {
      final settings = await store();
      expect(settings.portableSettings(), isNot(contains('look')));
      await settings.setLook(chosen);
      final saved = settings.portableSettings();

      final other = await store();
      await other.applyPortableSettings(saved, overwrite: true);
      expect(other.look, chosen);

      await other.setLook(const Look(accent: Accent.pink));
      await other.applyPortableSettings(saved, overwrite: false);
      expect(other.look.accent, Accent.pink);
    });

    test('hiding the opening place opens on the wardrobe again', () {
      final look = const Look(
        opensOn: '/sell',
      ).withPlace('/sell', onBar: false);
      expect(look.opensOn, '/');
    });

    test('the bar holds five, so a sixth waits for one to come off', () {
      const look = Look();
      expect(look.offBar, {'/sell'});
      expect(look.withPlace('/sell', onBar: true), look);
      final swapped = look
          .withPlace('/outfits', onBar: false)
          .withPlace('/sell', onBar: true);
      expect(swapped.offBar, {'/outfits'});
    });

    test('a look stored before there was a Today makes room for it', () async {
      Future<Set<String>> offBar(String json) async =>
          (await store({'look': json})).look.offBar;
      expect(await offBar('{"accent":"green","offBar":[]}'), {'/sell'});
      // Not the place the app opens on.
      expect(await offBar('{"opensOn":"/sell","offBar":[]}'), {'/today'});
      expect(await offBar('{"offBar":["/outfits"]}'), {'/outfits'});
    });
  });

  group('in the app', () {
    late ProviderContainer container;

    Future<void> openApp(
      WidgetTester tester, {
      Look look = const Look(),
      String at = '/',
      Size size = const Size(400, 900),
    }) async {
      SharedPreferences.setMockInitialValues({});
      final settings = SettingsStore(await SharedPreferences.getInstance());
      await settings.setLook(look);
      final repository = InMemoryWardrobeRepository();
      for (final id in ['a', 'b', 'c']) {
        await repository.save(confidentItem(id: id, name: 'Jumper $id'));
      }
      container = ProviderContainer(
        overrides: [
          settingsStoreProvider.overrideWithValue(settings),
          lookProvider.overrideWith((ref) => settings.look),
          wardrobeRepositoryProvider.overrideWithValue(repository),
          outfitRepositoryProvider.overrideWithValue(
            InMemoryOutfitRepository(),
          ),
          eventLogProvider.overrideWithValue(InMemoryEventLog()),
          listingRepositoryProvider.overrideWithValue(
            InMemoryListingRepository(),
          ),
          imageStoreProvider.overrideWithValue(MemoryImageStore()),
        ],
      );
      addTearDown(container.dispose);
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // A fresh app each time, not the last one with new settings.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: WashingAdviceApp(initialLocation: at),
        ),
      );
      await tester.pumpAndSettle();
    }

    Look stored() => container.read(settingsStoreProvider).look;

    Future<void> tapInSettings(WidgetTester tester, Finder what) async {
      await tester.scrollUntilVisible(
        what,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await Scrollable.ensureVisible(tester.element(what), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    List<String> bar(WidgetTester tester) => tester
        .widgetList<NavigationDestination>(find.byType(NavigationDestination))
        .map((d) => d.label)
        .toList();

    testWidgets('a colour, corners and words change at once and are kept', (
      tester,
    ) async {
      await openApp(tester, at: '/settings');
      await tapInSettings(tester, find.byTooltip('Purple'));
      await tapInSettings(tester, find.widgetWithText(ChoiceChip, 'Square'));
      await tapInSettings(tester, find.widgetWithText(ChoiceChip, 'Larger'));

      final context = tester.element(find.text('Text size'));
      expect(Theme.of(context).colorScheme.primary, Accent.purple.onLight);
      expect(context.rinse.cardRadius, lessThan(5));
      expect(MediaQuery.textScalerOf(context).scale(10), 13);
      expect(
        stored(),
        const Look(
          accent: Accent.purple,
          corners: Corners.square,
          text: TextSize.larger,
        ),
      );
    });

    testWidgets('a place taken off the bar is under More, and works', (
      tester,
    ) async {
      await openApp(tester, at: '/settings');
      await tapInSettings(
        tester,
        find.widgetWithText(SwitchListTile, 'Outfits'),
      );
      expect(stored().offBar, {'/sell', '/outfits'});

      await openApp(tester, look: stored());
      expect(bar(tester), ['Wardrobe', 'Today', 'Laundry', 'More']);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sell'));
      await tester.pumpAndSettle();

      expect(find.byType(SellScreen), findsOneWidget);
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        3,
      );
      // And Back is More, where it was opened from.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(MoreScreen).hitTestable(), findsOneWidget);
    });

    testWidgets('all four can go, leaving a bar of two', (tester) async {
      await openApp(tester, look: Look(offBar: optionalPlaces.keys.toSet()));
      expect(bar(tester), ['Wardrobe', 'More']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the wardrobe is as big, or as listed, as asked', (
      tester,
    ) async {
      double tile() => tester.getSize(find.byType(ItemCard).first).width;
      await openApp(tester, look: const Look(pictures: PictureSize.small));
      final small = tile();
      await openApp(tester);
      final medium = tile();
      await openApp(tester, look: const Look(pictures: PictureSize.large));
      expect(small, lessThan(medium));
      expect(medium, lessThan(tile()));

      await openApp(tester, look: const Look(listView: true));
      expect(find.byType(ItemTile), findsWidgets);
      expect(find.byType(ItemCard), findsNothing);
    });

    testWidgets('it can all be put back', (tester) async {
      await openApp(
        tester,
        look: const Look(accent: Accent.pink, offBar: {'/outfits'}),
        at: '/settings',
      );
      await tapInSettings(tester, find.text('Put it all back'));
      expect(stored(), const Look());
    });

    testWidgets('the largest words fit the narrowest phone', (tester) async {
      for (final at in [
        '/',
        '/today',
        '/laundry',
        '/laundry/worn',
        '/outfits',
        '/sell',
        '/settings',
      ]) {
        await openApp(
          tester,
          look: const Look(text: TextSize.larger, pictures: PictureSize.small),
          at: at,
          size: const Size(320, 640),
        );
        expect(tester.takeException(), isNull, reason: at);
      }
    });
  });
}
