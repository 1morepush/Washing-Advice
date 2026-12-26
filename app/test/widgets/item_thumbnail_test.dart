/// Whether a garment can be seen against the tile it is drawn on.
///
/// A cutout is transparent, so what shows behind it decides whether a white
/// shirt or a black one is there at all. Every garment is on the same grey, in
/// each appearance, and that grey has to show all of them. A ground worked out
/// per garment showed each a little better and made the wardrobe a patchwork.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/theme.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/widgets/item_thumbnail.dart';

import '../support/contrast.dart';
import '../support/fixtures.dart';

/// A one-pixel PNG. The thumbnail only asks for bytes to hand to the image
/// widget, and a real image keeps the decoder from having an opinion.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA'
  '60e6kgAAAABJRU5ErkJggg==',
);

void main() {
  late MemoryImageStore images;

  setUp(() => images = MemoryImageStore());

  /// A garment of [hex], with a cutout to put a backdrop behind.
  Future<WardrobeItem> garment(String hex) async {
    final uri = await images.save(_png, name: 'garment-${hex.substring(1)}');
    final item = confidentItem(id: 'g', name: 'Garment', hex: hex);
    return item.copyWith(
      photos: PhotoSet([
        ItemPhoto(
          uri: uri,
          cutoutUri: uri,
          role: PhotoRole.front,
          capturedAt: DateTime.utc(2026, 1, 1),
        ),
      ]),
    );
  }

  /// What is painted behind [item]'s picture in [theme].
  Future<Color> tileSeen(
    WidgetTester tester,
    ThemeData theme,
    WardrobeItem item,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [imageStoreProvider.overrideWithValue(images)],
        child: MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(child: ItemThumbnail(item: item, size: 80)),
          ),
        ),
      ),
    );
    // Settled, not just built: the bytes arrive from the store a frame after
    // the first build, and a theme that has replaced another is still fading
    // in. Read halfway through that, a backdrop is a blend of two themes and
    // belongs to neither.
    await tester.pumpAndSettle();

    // The outermost box that paints a fill.
    final tile = tester
        .widgetList<DecoratedBox>(
          find.descendant(
            of: find.byType(ItemThumbnail),
            matching: find.byType(DecoratedBox),
          ),
        )
        .map((box) => (box.decoration as BoxDecoration).color)
        .nonNulls
        .first;
    return Color.alphaBlend(tile, theme.scaffoldBackgroundColor);
  }

  final amoled = AppTheme.amoled();
  final dark = AppTheme.dark();
  final light = AppTheme.light();

  const floor = 1.5;

  final themes = {'light': light, 'dark': dark, 'amoled': amoled};
  const garments = {
    'charcoal': '#3C3F44',
    'navy': '#1F2A44',
    'black': '#1B1B1F',
    'white': '#F4F4F2',
    'cream': '#F1E4C8',
  };

  Color rgb(String hex) =>
      Color(0xFF000000 | int.parse(hex.substring(1), radix: 16));

  for (final MapEntry(key: themeName, value: theme) in themes.entries) {
    for (final MapEntry(key: name, value: hex) in garments.entries) {
      testWidgets('$name clears the legibility floor in $themeName', (
        tester,
      ) async {
        final item = await garment(hex);

        final seen = contrastBetween(
          rgb(hex),
          await tileSeen(tester, theme, item),
        );

        expect(seen, greaterThanOrEqualTo(floor));
      });
    }

    testWidgets('every garment is on the same grey in $themeName', (
      tester,
    ) async {
      final grey = theme.extension<RinseShape>()!.garmentTile;
      for (final hex in garments.values) {
        expect(await tileSeen(tester, theme, await garment(hex)), grey);
      }
      // A garment with no picture is drawn, on the same tile.
      final drawn = confidentItem(id: 'd', name: 'Drawn', hex: '#1F2A44');
      expect(await tileSeen(tester, theme, drawn), grey);
    });
  }
}
