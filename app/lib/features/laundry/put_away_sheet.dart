/// Putting away what is dry: one button for the lot, and the list of what goes
/// back where.
///
/// Grouped by where things live, because that is the order they are put away
/// in. Anything still damp is unticked and stays on the line.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../widgets/item_thumbnail.dart';
import '../../widgets/rinse_kit.dart';
import '../history/undo.dart';
import 'laundry_controller.dart';
import '../../widgets/wide_layout.dart';

Future<void> showPutAway(BuildContext context, List<WardrobeItem> items) async {
  final ids = await showSheet<List<ItemId>>(
    context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) =>
        FractionallySizedBox(heightFactor: 0.85, child: _PutAway(items: items)),
  );
  if (ids == null || ids.isEmpty || !context.mounted) return;
  final laundry = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(laundryControllerProvider);
  await withUndo(
    context,
    ids: ids,
    action: () => laundry.move(ids, LifecycleState.active),
    message: () => ids.length == 1
        ? '1 garment back in the wardrobe.'
        : '${ids.length} garments back in the wardrobe.',
  );
}

class _PutAway extends StatefulWidget {
  const _PutAway({required this.items});

  final List<WardrobeItem> items;

  @override
  State<_PutAway> createState() => _PutAwayState();
}

class _PutAwayState extends State<_PutAway> {
  final Set<ItemId> _damp = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final byPlace = {
      for (final category in ItemCategory.values)
        category: [
          for (final item in widget.items)
            if (item.category == category) item,
        ],
    }..removeWhere((_, items) => items.isEmpty);
    final dry = [
      for (final item in widget.items)
        if (!_damp.contains(item.id)) item.id,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text('Put away', style: theme.textTheme.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
          child: Text(
            'Untick anything still damp.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              for (final MapEntry(key: place, value: items)
                  in byPlace.entries) ...[
                SectionLabel('${place.label} (${items.length})'),
                for (final item in items)
                  CheckboxListTile(
                    value: !_damp.contains(item.id),
                    onChanged: (on) => setState(
                      () => on ?? false
                          ? _damp.remove(item.id)
                          : _damp.add(item.id),
                    ),
                    secondary: ItemThumbnail(item: item, size: 44),
                    title: Text(item.displayName),
                  ),
              ],
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: FilledButton.icon(
              onPressed: dry.isEmpty
                  ? null
                  : () => Navigator.of(context).pop(dry),
              icon: const Icon(Icons.checkroom_outlined),
              label: Text(
                dry.isEmpty
                    ? 'Nothing is dry yet'
                    : dry.length == 1
                    ? 'Put it away'
                    : dry.length == widget.items.length
                    ? 'Put away all ${dry.length}'
                    : 'Put away ${dry.length}',
              ),
            ),
          ),
        ),
      ],
    );
  }
}
