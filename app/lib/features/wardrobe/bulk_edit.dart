/// Changing several garments at once, from a selection in the Wardrobe.
///
/// What is offered is what is the same for many garments: a season, a brand, a
/// favourite, how often it is washed, packing away and deleting. A name, a
/// photograph and a care label belong to one garment and stay on its page.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../history/undo.dart';
import '../laundry/laundry_controller.dart';
import 'delete_garments.dart';
import '../../widgets/wide_layout.dart';

enum _Edit { season, brand, favorite, unfavorite, wash, pack, unpack, delete }

/// Asks what to change about [items] and changes it. True once something was
/// done, which is when the selection has served its purpose.
Future<bool> editSeveral(BuildContext context, List<WardrobeItem> items) async {
  final edit = await showSheet<_Edit>(
    context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _Menu(items: items),
  );
  if (edit == null || !context.mounted) return false;

  final n = items.length;
  final what = n == 1 ? items.single.displayName : '$n garments';

  Future<void> move(LifecycleState from, LifecycleState to, String said) {
    final ids = [
      for (final item in items)
        if (item.lifecycle == from) item.id,
    ];
    final container = ProviderScope.containerOf(context, listen: false);
    return withUndo(
      context,
      ids: ids,
      action: () => container.read(laundryControllerProvider).move(ids, to),
      message: () => ids.length == 1
          ? '1 garment $said.'
          : '${ids.length} garments $said.',
    );
  }

  switch (edit) {
    case _Edit.season:
      final seasons = await showDialog<Set<Season>>(
        context: context,
        builder: (_) => _SeasonDialog(items: items),
      );
      if (seasons == null || !context.mounted) return false;
      await _change(
        context,
        items,
        (item) => item.copyWith(seasons: seasons),
        (item, was) => item.copyWith(seasons: was.seasons),
        seasons.isEmpty ? 'Season cleared on $what.' : 'Season set on $what.',
      );
    case _Edit.brand:
      final brand = await showDialog<String>(
        context: context,
        builder: (_) => _BrandDialog(items: items),
      );
      if (brand == null || !context.mounted) return false;
      final name = brand.trim();
      await _change(
        context,
        items,
        (item) => name.isEmpty
            ? item.copyWith(clearBrand: true)
            : item.copyWith(brand: Confident.fromUser(name)),
        (item, was) => was.brand == null
            ? item.copyWith(clearBrand: true)
            : item.copyWith(brand: was.brand),
        name.isEmpty ? 'Brand cleared on $what.' : 'Brand set on $what.',
      );
    case _Edit.favorite || _Edit.unfavorite:
      final on = edit == _Edit.favorite;
      await _change(
        context,
        items,
        (item) => item.copyWith(isFavorite: on),
        (item, was) => item.copyWith(isFavorite: was.isFavorite),
        on ? '$what added to favorites.' : '$what taken out of favorites.',
      );
    case _Edit.wash:
      final wears = await showDialog<int>(
        context: context,
        builder: (_) => const _WashDialog(),
      );
      if (wears == null || !context.mounted) return false;
      await _change(
        context,
        items,
        (item) => wears < 0
            ? item.copyWith(clearWearsBeforeWash: true)
            : item.copyWith(wearsBeforeWash: wears),
        (item, was) => was.wearsBeforeWash == null
            ? item.copyWith(clearWearsBeforeWash: true)
            : item.copyWith(wearsBeforeWash: was.wearsBeforeWash),
        'Wash habit set on $what.',
      );
    case _Edit.pack:
      await move(LifecycleState.active, LifecycleState.stored, 'packed away');
    case _Edit.unpack:
      await move(LifecycleState.stored, LifecycleState.active, 'brought back');
    case _Edit.delete:
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) {
          final scheme = Theme.of(context).colorScheme;
          return AlertDialog(
            title: Text(n == 1 ? 'Delete this item?' : 'Delete $n items?'),
            content: Text(
              '${n == 1 ? '"$what" and its' : 'They and their'} photos will be '
              "gone for good. This can't be undone.",
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton.tonal(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.errorContainer,
                  foregroundColor: scheme.onErrorContainer,
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: Text(n == 1 ? 'Delete' : 'Delete $n'),
              ),
            ],
          );
        },
      );
      if (sure != true || !context.mounted) return false;
      final messenger = ScaffoldMessenger.of(context);
      await deleteGarments(
        ProviderScope.containerOf(context, listen: false),
        items,
      );
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Deleted $what.')));
  }
  return true;
}

/// Applies [change] to the stored [items] and offers to [revert] it.
///
/// Reverting puts back only what was changed, on the garment as it is by then,
/// so a wear logged in those few seconds is not lost with it.
Future<void> _change(
  BuildContext context,
  List<WardrobeItem> items,
  WardrobeItem Function(WardrobeItem item) change,
  WardrobeItem Function(WardrobeItem item, WardrobeItem was) revert,
  String said,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final repository = container.read(wardrobeRepositoryProvider);

  Future<List<WardrobeItem>> apply(
    WardrobeItem Function(WardrobeItem item) how,
  ) async {
    final stored = [
      for (final item in await repository.byIds([
        for (final item in items) item.id,
      ]))
        if (item.lifecycle != LifecycleState.removed) item,
    ];
    final now = DateTime.now();
    await repository.saveAll([
      for (final item in stored) how(item).copyWith(updatedAt: now),
    ]);
    for (final item in stored) {
      container.invalidate(itemProvider(item.id));
    }
    return stored;
  }

  final before = {for (final item in await apply(change)) item.id: item};
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(said),
        duration: undoWindow,
        persist: false,
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => apply((item) {
            final was = before[item.id];
            return was == null ? item : revert(item, was);
          }),
        ),
      ),
    );
}

class _Menu extends StatelessWidget {
  const _Menu({required this.items});

  final List<WardrobeItem> items;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    ListTile entry(_Edit edit, IconData icon, String label, {Color? color}) =>
        ListTile(
          leading: Icon(icon, color: color),
          title: Text(label, style: TextStyle(color: color)),
          onTap: () => Navigator.of(context).pop(edit),
        );

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            entry(_Edit.season, Icons.wb_sunny_outlined, 'Set the season'),
            entry(_Edit.brand, Icons.sell_outlined, 'Set the brand'),
            entry(
              _Edit.wash,
              Icons.local_laundry_service_outlined,
              'Set how often they are washed',
            ),
            if (items.any((item) => !item.isFavorite))
              entry(_Edit.favorite, Icons.star_outline, 'Add to favorites'),
            if (items.any((item) => item.isFavorite))
              entry(_Edit.unfavorite, Icons.star_half, 'Take out of favorites'),
            if (items.any((item) => item.lifecycle == LifecycleState.active))
              entry(_Edit.pack, Icons.inventory_2_outlined, 'Pack away'),
            if (items.any((item) => item.lifecycle == LifecycleState.stored))
              entry(_Edit.unpack, Icons.unarchive_outlined, 'Bring back'),
            entry(_Edit.delete, Icons.delete_outline, 'Delete', color: error),
          ],
        ),
      ),
    );
  }
}

class _SeasonDialog extends StatefulWidget {
  const _SeasonDialog({required this.items});

  final List<WardrobeItem> items;

  @override
  State<_SeasonDialog> createState() => _SeasonDialogState();
}

class _SeasonDialogState extends State<_SeasonDialog> {
  /// Starts from what they all have, so nothing is ticked that is only true of
  /// some of them.
  late Set<Season> _seasons = widget.items
      .map((item) => item.seasons)
      .reduce((a, b) => a.intersection(b));

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Which seasons?'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Replaces the seasons on each of them.'),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final season in Season.values)
              FilterChip(
                label: Text(season.label),
                selected: _seasons.contains(season),
                onSelected: (on) => setState(() {
                  _seasons = {
                    for (final other in Season.values)
                      if (other == season ? on : _seasons.contains(other))
                        other,
                  };
                }),
              ),
          ],
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_seasons),
        child: const Text('Set'),
      ),
    ],
  );
}

class _BrandDialog extends ConsumerStatefulWidget {
  const _BrandDialog({required this.items});

  final List<WardrobeItem> items;

  @override
  ConsumerState<_BrandDialog> createState() => _BrandDialogState();
}

class _BrandDialogState extends ConsumerState<_BrandDialog> {
  late final _name = TextEditingController(
    text: {
      for (final item in widget.items) item.brand?.value ?? '',
    }.singleOrNull,
  );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final known = ref.watch(knownBrandsProvider).valueOrNull ?? const [];
    return AlertDialog(
      title: const Text('Which brand?'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _name,
              autofocus: known.isEmpty,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(labelText: 'Brand'),
              onSubmitted: (value) => Navigator.of(context).pop(value),
            ),
            if (known.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  for (final brand in known.take(12))
                    ActionChip(
                      label: Text(brand),
                      onPressed: () => Navigator.of(context).pop(brand),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: const Text('Set'),
        ),
      ],
    );
  }
}

class _WashDialog extends StatelessWidget {
  const _WashDialog();

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('How many wears before a wash?'),
    content: Wrap(
      spacing: 8,
      children: [
        for (final (label, value) in const [
          ('The usual', -1),
          ('1', 1),
          ('2', 2),
          ('3', 3),
          ('4', 4),
          ('6', 6),
          ('8', 8),
          ('10', 10),
          ('Only when I say', 0),
        ])
          ActionChip(
            label: Text(label),
            onPressed: () => Navigator.of(context).pop(value),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
    ],
  );
}
