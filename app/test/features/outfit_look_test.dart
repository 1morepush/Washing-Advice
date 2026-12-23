/// An outfit idea opens on the outfit: one picture of it, and whole names.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/theme.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/outfits/outfit_pieces.dart';
import 'package:washing_advice/features/wardrobe/widgets/item_card.dart';
import 'package:washing_advice/widgets/item_thumbnail.dart';

import '../support/fixtures.dart';

void main() {
  final blouse = confidentItem(
    id: 'blouse',
    name: 'Cream silk blouse with a long name',
    hex: '#F2E8D5',
  );
  final trousers = confidentItem(
    id: 'trousers',
    name: 'Black tailored trousers',
    type: ItemType.trousers,
    hex: '#1C1C1E',
  );

  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    ThemeData? theme,
    double width = 352,
    double textScale = 1,
  }) => tester.pumpWidget(
    ProviderScope(
      overrides: [imageStoreProvider.overrideWithValue(MemoryImageStore())],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: SingleChildScrollView(
              child: Center(
                child: SizedBox(width: width, child: child),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  testWidgets('the pieces are laid out as worn, top above bottoms', (
    tester,
  ) async {
    await pump(tester, OutfitPieces(items: [trousers, blouse]));

    Rect at(WardrobeItem item) => tester.getRect(
      find.byWidgetPredicate((w) => w is ItemThumbnail && w.item == item),
    );
    expect(at(blouse).center.dy, lessThan(at(trousers).top));
    expect(at(blouse).height, greaterThan(100));
    expect(find.byTooltip('Save or send a picture'), findsOneWidget);
  });

  testWidgets('no name is cut off, at larger text on a narrow phone too', (
    tester,
  ) async {
    await pump(
      tester,
      OutfitPieces(items: [blouse, trousers]),
      width: 252,
      textScale: 1.3,
    );
    expect(tester.takeException(), isNull);
    expect(find.text(blouse.displayName), findsOneWidget);
    expect(find.text(trousers.displayName), findsOneWidget);
  });

  for (final (name, theme) in [
    ('light', AppTheme.light()),
    ('dark', AppTheme.dark()),
  ]) {
    testWidgets('a pale and a dark garment both show on the ground in $name', (
      tester,
    ) async {
      late Color ground;
      await pump(
        tester,
        Builder(
          builder: (context) {
            ground = outfitGround(context, [blouse, trousers]);
            return const SizedBox();
          },
        ),
        theme: theme,
      );
      for (final hex in [0xFFF2E8D5, 0xFF1C1C1E]) {
        final a = Color(hex).computeLuminance() + 0.05;
        final b = ground.computeLuminance() + 0.05;
        expect(a > b ? a / b : b / a, greaterThan(1.3));
      }
    });
  }

  testWidgets('wardrobe tiles stay level whether a name needs two lines', (
    tester,
  ) async {
    await pump(
      tester,
      Row(
        children: [
          for (final item in [blouse, confidentItem(id: 'tee', name: 'Tee')])
            SizedBox(width: 121, height: 200, child: ItemCard(item: item)),
        ],
      ),
    );
    final tiles = find.byType(ItemThumbnail);
    expect(tester.getSize(tiles.at(0)), tester.getSize(tiles.at(1)));
    expect(tester.takeException(), isNull);
  });
}
