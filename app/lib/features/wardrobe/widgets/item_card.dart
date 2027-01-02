/// One garment in the grid.
///
/// The grid exists because of cutouts and would not be worth having without
/// them. A grid of photographs taken on assorted beds is a patchwork of
/// backgrounds with clothes somewhere inside; a grid of garments on
/// transparency is a rail you can scan the way you would scan an actual
/// wardrobe — by shape and colour, before reading a single word.
///
/// Rinse draws it as a soft square (the "well" the garment sits on) with the
/// name and type underneath on the page itself, not as a card: a card round
/// every tile would put a shadow behind two hundred things.
library;

import 'package:flutter/material.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../../core/theme.dart';
import '../../../widgets/item_thumbnail.dart';
import '../../../widgets/motion.dart';
import '../../../widgets/rinse_kit.dart';

class ItemCard extends StatelessWidget {
  const ItemCard({
    required this.item,
    this.onTap,
    this.onLongPress,
    this.selected = false,
    this.copies = 1,
    super.key,
  });

  final WardrobeItem item;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Whether this garment is one of the ones currently picked out.
  final bool selected;

  /// How many identical garments this cell stands for.
  final int copies;

  /// The height the words under the tile are given: two lines of name and one
  /// of type, at the reader's text size.
  ///
  /// The same for every card whether or not its name needs both lines, so the
  /// tiles in a row stay level.
  static double captionHeight(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    // Every card asks, on every build, and the answer only changes with the
    // type or its size, so the measuring is done once for each.
    final asked = (text.titleSmall, text.bodySmall, scaler);
    if (_measured case (final last, final height) when last == asked) {
      return height;
    }
    double line(TextStyle? style) {
      final painter = TextPainter(
        text: TextSpan(text: 'Ag', style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
      )..layout();
      final height = painter.height;
      painter.dispose();
      return height;
    }

    final height =
        (_captionGap + 2 * line(text.titleSmall) + line(text.bodySmall))
            .ceilToDouble();
    _measured = (asked, height);
    return height;
  }

  static ((TextStyle?, TextStyle?, TextScaler), double)? _measured;

  static const double _captionGap = 6;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Pressable(
      enabled: onTap != null,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: context.rinse.tileBorderRadius,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              // The ring is drawn over the tile rather than a badge laid on it:
              // a cell is mostly picture, and a tick competes with the two
              // badges that are already there for care labels and favourites.
              child: GarmentWell(
                selected: selected,
                color: Colors.transparent,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GarmentHero(
                      id: item.id,
                      tile: context.rinse.garmentTile,
                      child: ItemThumbnail(item: item, size: double.infinity),
                    ),
                    // Overlaid rather than given their own row: the picture is
                    // what the grid is for, and a badge strip under every tile
                    // would take that space from all of them to serve a few.
                    // Top left, because the care and favourite badges already
                    // own the right corner and a count that moved depending on
                    // what else was true would be hard to find twice.
                    if (copies > 1)
                      Positioned(
                        top: 6,
                        left: 6,
                        child: CountBadge('×$copies'),
                      ),
                    if (item.needsCareTagScan || item.isFavorite)
                      Positioned(
                        top: 6,
                        right: 6,
                        child: DecoratedBox(
                          // Soft card pill behind the corner icons so they stay
                          // readable on the mid-grey tile and over real photos
                          // in Light, Dark and AMOLED.
                          decoration: BoxDecoration(
                            color: theme.colorScheme.surfaceContainerLowest
                                .withValues(alpha: 0.92),
                            borderRadius: BorderRadius.circular(999),
                            border: context.rinse.cardEdge == BorderSide.none
                                ? null
                                : Border.fromBorderSide(context.rinse.cardEdge),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 3,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (item.needsCareTagScan)
                                  Semantics(
                                    label: 'Needs care label scan',
                                    child: Icon(
                                      Icons.document_scanner_outlined,
                                      size: 16,
                                      color: theme.colorScheme.tertiary,
                                    ),
                                  ),
                                if (item.needsCareTagScan && item.isFavorite)
                                  const SizedBox(width: 2),
                                if (item.isFavorite)
                                  Semantics(
                                    label: 'Favorite',
                                    child: Icon(
                                      Icons.star,
                                      size: 16,
                                      color: context.rinse.textAccent,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              height: captionHeight(context),
              padding: const EdgeInsets.fromLTRB(4, _captionGap, 4, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.displayName,
                    // Three across a phone leaves each about fourteen letters,
                    // and "Cream silk blou…" is not a name.
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    // The type, not the full composition. A grid cell has room
                    // for one line, and "Sweater" identifies the thing while
                    // "78% Cotton, 20% Polyester, 2% Elastane" truncates to
                    // "78% Cotton, 20% Poly…" and identifies nothing.
                    item.type.value.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
