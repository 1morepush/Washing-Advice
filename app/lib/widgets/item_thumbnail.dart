/// The picture shown for an item in a list.
///
/// Prefers the background-removed cutout, which is the entire reason cutouts
/// exist: a column of garments floating on the page can be scanned at a
/// glance, whereas a column of photographs taken on assorted beds and carpets
/// cannot — every row shares a busy background and the eye has to hunt for the
/// clothing in each one.
///
/// Falls back to the garment's silhouette ([GarmentGlyph]) filled with the
/// colour the app stored for it, which needs no files at all. That fallback is
/// not a consolation prize: it is what the wardrobe looked like before this
/// feature, and it still works when the image is missing, the cutout failed,
/// or the user restored a backup that carried the database but not the
/// pictures. A silhouette rather than a bare colour disc because six grey
/// shorts and a grey jumper were otherwise the same grey circle; the outline
/// ([RinseShape.garmentEdge]) keeps a black sock visible on a black screen.
library;

import 'package:flutter/material.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../core/theme.dart';
import 'garment_glyph.dart';
import 'rinse_kit.dart';
import 'stored_image.dart';

class ItemThumbnail extends StatelessWidget {
  const ItemThumbnail({
    required this.item,
    this.size = 56,
    this.backdrop = true,
    this.trimmed = false,
    super.key,
  });

  final WardrobeItem item;
  final double size;

  /// Whether to draw the garment tile ([RinseShape.garmentTile]) behind it.
  ///
  /// On by default because a cutout is transparent, and transparency takes the
  /// colour of whatever is behind it — so a white shirt on a pale card simply
  /// disappears, which is the exact failure the feature exists to prevent.
  final bool backdrop;

  /// Whether the garment fills the picture, a cutout's empty margin left out.
  /// For the garment's own page; a list shows every picture by its frame.
  final bool trimmed;

  @override
  Widget build(BuildContext context) {
    final uri = item.photos.displayImageUri;
    if (uri == null) {
      // Without a backdrop the silhouette stands bare on whatever tile the
      // caller drew (the garment page's hero), not on a second well.
      if (!backdrop) {
        return SizedBox.square(
          dimension: size,
          child: Center(
            child: FractionallySizedBox(
              widthFactor: size.isFinite ? 0.74 : 0.92,
              heightFactor: size.isFinite ? 0.74 : 0.92,
              child: _Silhouette(item: item),
            ),
          ),
        );
      }
      return _Silhouette(item: item, size: size);
    }

    // `size` may be `double.infinity` in a grid cell, where the parent decides
    // the box. `SizedBox` handles that by taking all the space offered.
    return SizedBox(
      width: size,
      height: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backdrop ? context.rinse.garmentTile : null,
          borderRadius: context.rinse.tileBorderRadius,
        ),
        child: Padding(
          padding: EdgeInsets.all(size.isFinite ? size * 0.06 : 6),
          child: StoredImage(
            uri: uri,
            // `contain`, never `cover`: a cutout has transparent margins and
            // the shape *is* the information. Cropping to fill a square would
            // cut the sleeves off the thing being recognised.
            fit: BoxFit.contain,
            trimmed: trimmed,
            // The swatch stands in while the picture loads and if it never
            // does: the file is gone, or it was never an image. A silhouette
            // rather than a gap is what the wardrobe looked like before there
            // were pictures, and it still tells one garment from another.
            fallback: _Silhouette(item: item),
          ),
        ),
      ),
    );
  }
}

/// The garment's silhouette in the colour the app stored for it.
///
/// Drawn from the CIELAB palette rather than from a photo: it works before any
/// image has loaded, and it shows what the app *believes* the colour to be,
/// which is what decides which pile the garment lands in. A silhouette that
/// disagrees with the photo beside it is a bug worth seeing.
///
/// With a [size] it sits on a full tile, like a photograph does; without one
/// it is the bare glyph, for standing in inside a tile that is already there.
/// The tile is the same grey a photograph gets, so a drawn garment and a
/// photographed one sit side by side as one set.
class _Silhouette extends StatelessWidget {
  const _Silhouette({required this.item, this.size});

  final WardrobeItem item;

  /// The tile's side, or null for the bare glyph that fills what it is given.
  final double? size;

  @override
  Widget build(BuildContext context) {
    final glyph = GarmentGlyph(
      kind: glyphKindFor(item.type.value),
      fill: _fill(context),
      edge: context.rinse.garmentEdge,
    );
    if (size == null) return Center(child: glyph);
    final well = GarmentWell(
      color: context.rinse.garmentTile,
      size: size!.isFinite ? size : null,
      // 74% as in the design: the silhouette fills the tile without touching
      // its rounded corners. In a grid cell the tile is the whole picture and
      // a photograph fills nearly all of it, so there the silhouette does too.
      child: FractionallySizedBox(
        widthFactor: size!.isFinite ? 0.74 : 0.88,
        heightFactor: size!.isFinite ? 0.74 : 0.88,
        child: glyph,
      ),
    );
    // Told to fill its cell, it has to be made to: under loose constraints the
    // well shrinks to the glyph, and a drawn garment came out three quarters
    // the size of a photographed one beside it.
    return size!.isFinite ? well : SizedBox.expand(child: well);
  }

  /// The dominant stored colour, or a neutral when none was recorded.
  ///
  /// One colour, not two: the glyph is one shape, and a hard split down a
  /// jumper would show a pattern nobody recorded.
  Color _fill(BuildContext context) {
    final colors = item.colors.value.colors;
    if (colors.isEmpty) {
      return Theme.of(
        context,
      ).colorScheme.onSurfaceVariant.withValues(alpha: 0.35);
    }
    return Color(0xFF000000 | colors.first.rgb);
  }
}
