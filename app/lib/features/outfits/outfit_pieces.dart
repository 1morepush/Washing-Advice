/// The garments in an outfit, laid out flat as one picture.
///
/// Shared by the two sections that show outfits nobody has saved yet — the ones
/// the core built and the ones a model proposed. They are different in kind and
/// deliberately labelled apart, but a shirt is a shirt: drawing it two slightly
/// different ways would make the difference between the sections look like a
/// difference between the clothes.
///
/// One picture rather than a row of tiles, because the question is whether the
/// pieces go *together*, and four small squares make somebody assemble that in
/// their head. The arrangement is the core's [flatLay], the same one the
/// picture you can save uses.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/theme.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/motion.dart';
import '../../widgets/photo_viewer.dart';
import 'outfit_picture.dart';

class OutfitPieces extends StatelessWidget {
  const OutfitPieces({required this.items, super.key});

  final List<WardrobeItem> items;

  /// The tallest the picture gets, so a tablet is not filled by one outfit.
  static const double _maxSide = 380;

  @override
  Widget build(BuildContext context) {
    final rinse = context.rinse;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Capped so a wide screen doesn't stretch the grey tile into a vast
        // banner around four garments.
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxSide),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: rinse.garmentTile,
                borderRadius: rinse.tileBorderRadius,
              ),
              child: Stack(
                children: [
                  AspectRatio(
                    aspectRatio: 1,
                    child: LayoutBuilder(
                      builder: (context, box) => Stack(
                        children: [
                          for (final piece in flatLay(items))
                            Positioned(
                              // Grown a little past its box: laid-out clothes
                              // overlap, and small ones floating apart read as
                              // a catalogue.
                              left: (piece.rect.left - 0.02) * box.maxWidth,
                              top: (piece.rect.top - 0.02) * box.maxHeight,
                              width: (piece.rect.width + 0.04) * box.maxWidth,
                              height:
                                  (piece.rect.height + 0.04) * box.maxHeight,
                              child: _Piece(item: piece.item),
                            ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: IconButton(
                      tooltip: 'Save or send a picture',
                      onPressed: () => showOutfitPicture(context, items: items),
                      // The page's ink: the quieter icon colour is lost on the grey.
                      color: Theme.of(context).colorScheme.onSurface,
                      icon: const Icon(Icons.ios_share, size: 20),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        // Every garment by its whole name. They wrap rather than being cut
        // off, and each opens its garment, as its picture does.
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [for (final item in items) _Name(item: item)],
        ),
      ],
    );
  }
}

void _open(BuildContext context, WardrobeItem item) =>
    context.push('/item/${item.id.value}');

class _Piece extends StatelessWidget {
  const _Piece({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context) => Pressable(
    child: GestureDetector(
      onTap: () => _open(context, item),
      child: EnlargeOnTap(
        item: item,
        onLongPress: true,
        // Bare on the shared ground, so the outfit reads as one picture.
        child: ItemThumbnail(
          item: item,
          size: double.infinity,
          backdrop: false,
        ),
      ),
    ),
  );
}

class _Name extends StatelessWidget {
  const _Name({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context) => ActionChip(
    label: Text(item.displayName),
    tooltip: 'Open ${item.displayName}',
    visualDensity: VisualDensity.compact,
    onPressed: () => _open(context, item),
  );
}
