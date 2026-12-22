/// The garments in an outfit, laid out side by side.
///
/// Shared by the two tabs that show outfits nobody has saved yet — the ones
/// the core built and the ones a model proposed. They are different in kind and
/// deliberately kept on separate tabs, but a shirt is a shirt: drawing it two
/// slightly different ways would make the difference between the tabs look like
/// a difference between the clothes.
library;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/theme.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/photo_viewer.dart';

class OutfitPieces extends StatelessWidget {
  const OutfitPieces({required this.items, super.key});

  final List<WardrobeItem> items;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final item in items)
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(right: 10),
            child: _Piece(item: item),
          ),
        ),
    ],
  );
}

class _Piece extends StatelessWidget {
  const _Piece({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InkWell(
      onTap: () => context.push('/item/${item.id.value}'),
      borderRadius: context.rinse.tileBorderRadius,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: EnlargeOnTap(
              item: item,
              onLongPress: true,
              child: ItemThumbnail(item: item, size: double.infinity),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            item.displayName,
            // Two, because four across a phone leave each about nine letters:
            // one line made "Cream si…" of the cream silk blouse.
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            item.type.value.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
