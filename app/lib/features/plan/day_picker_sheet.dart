/// Choosing what to wear on one day: an idea, a saved outfit, or piece by piece.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/rinse_kit.dart';
import '../calendar/calendar_providers.dart';
import '../calendar/calendar_words.dart';
import 'week_plan_providers.dart';
import '../../widgets/wide_layout.dart';

Future<void> showDayPicker(BuildContext context, CalendarDate date) =>
    showSheet<void>(
      context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => DayPickerSheet(date: date),
    );

class DayPickerSheet extends ConsumerStatefulWidget {
  const DayPickerSheet({required this.date, super.key});

  final CalendarDate date;

  @override
  ConsumerState<DayPickerSheet> createState() => _DayPickerSheetState();
}

class _DayPickerSheetState extends ConsumerState<DayPickerSheet> {
  Occasion _occasion = Occasion.everyday;
  late final Set<ItemId> _picked = {
    ...?ref.read(weekPlanProvider)[widget.date]?.itemIds,
  };

  void _choose(Iterable<ItemId> ids, {String? name}) {
    ref
        .read(weekPlanProvider.notifier)
        .put(widget.date, PlannedOutfit(itemIds: ids.toList(), name: name));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = ref.watch(calendarTodayProvider);
    final ideas = ref.watch(dayIdeasProvider((widget.date, _occasion)));
    final saved = ref.watch(savedOutfitsProvider).valueOrNull ?? const [];
    final items = [
      for (final item
          in ref.watch(ownedItemsProvider).valueOrNull ??
              const <WardrobeItem>[])
        if (OutfitSlot.ofType(item.type.value) != null) item,
    ];
    final byId = {for (final item in items) item.id: item};
    // Outfit order, so the picker reads top to toe.
    items.sort((a, b) {
      final slot = OutfitSlot.ofType(
        a.type.value,
      )!.index.compareTo(OutfitSlot.ofType(b.type.value)!.index);
      return slot != 0 ? slot : a.displayName.compareTo(b.displayName);
    });
    final picked = [
      for (final item in items)
        if (_picked.contains(item.id)) item.id,
    ];

    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              dayTitle(widget.date, relativeTo: today),
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      for (final occasion in Occasion.values)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(occasion.label),
                            selected: occasion == _occasion,
                            onSelected: (_) =>
                                setState(() => _occasion = occasion),
                          ),
                        ),
                    ],
                  ),
                ),
                const SectionLabel('Ideas'),
                if (ideas.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Text(
                      'No outfit for this from what is clean and not planned '
                      'already. Pick the pieces yourself below.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                for (final idea in ideas)
                  _Option(
                    items: idea.items,
                    onTap: () => _choose(idea.itemIds),
                  ),
                if (saved.isNotEmpty) const SectionLabel('Saved outfits'),
                for (final outfit in saved)
                  if (itemsOfOutfit(outfit, byId) case final pieces
                      when pieces.isNotEmpty)
                    _Option(
                      title: outfit.name,
                      items: pieces,
                      onTap: () => _choose(outfit.itemIds, name: outfit.name),
                    ),
                const SectionLabel('Pick the pieces'),
                for (final item in items)
                  CheckboxListTile(
                    value: _picked.contains(item.id),
                    onChanged: (on) => setState(
                      () => on ?? false
                          ? _picked.add(item.id)
                          : _picked.remove(item.id),
                    ),
                    secondary: ItemThumbnail(item: item, size: 44),
                    title: Text(item.displayName),
                    subtitle: item.lifecycle == LifecycleState.active
                        ? null
                        : Text(item.lifecycle.label),
                  ),
              ],
            ),
          ),
          if (picked.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: FilledButton(
                onPressed: () => _choose(picked),
                child: Text(
                  picked.length == 1
                      ? 'Plan 1 piece'
                      : 'Plan ${picked.length} pieces',
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({required this.items, required this.onTap, this.title});

  final String? title;
  final List<WardrobeItem> items;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: RinseCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title case final String title)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(title, style: theme.textTheme.titleSmall),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in items) ItemThumbnail(item: item, size: 52),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              [for (final item in items) item.displayName].join(', '),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
