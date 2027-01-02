/// The wardrobe list — the app's home.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/look.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/motion.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/state_view.dart';
import '../../widgets/status_message.dart';
import '../laundry/laundry_controller.dart';
import '../onboarding/server_nudge.dart';
import 'bulk_edit.dart';
import 'filter_sheet.dart';
import 'saved_filters.dart';
import 'wardrobe_notice.dart';
import 'widgets/item_card.dart';
import 'widgets/item_tile.dart';
import '../history/undo.dart';
import '../../widgets/wide_layout.dart';

/// The garments currently picked out, if any.
///
/// A full basket is the ordinary case, and taking it to the laundry screen one
/// garment at a time is the kind of tedium that gets a feature abandoned. Kept
/// on the screen rather than in the controller because it is a thing the *list*
/// is doing, and it ends the moment the last garment is unpicked.
final wardrobeSelectionProvider = StateProvider<Set<ItemId>>((ref) => {});

/// A desktop shortcut can focus the search while this branch is already open.
final wardrobeSearchRequestProvider = StateProvider<int>((ref) => 0);

/// Duplicate groups the user has opened up.
///
/// Collapsing is the default because six identical socks crowd out the garment
/// somebody was looking for. Expanding is per-group and not remembered across
/// visits: opening one is a thing you do to answer a question — which of these
/// have I actually worn — rather than a preference about your wardrobe.
final expandedGroupsProvider = StateProvider<Set<String>>((ref) => {});

/// Whether copies are collapsed at all.
///
/// Off is a real setting rather than a debug switch. The grouping is inferred
/// from facts the app happens to hold, so somebody whose wardrobe it reads
/// wrongly needs a way to simply stop it, and "tap each group open every time"
/// is not that.
final groupDuplicatesProvider = StateProvider<bool>((ref) => true);

class WardrobeScreen extends ConsumerWidget {
  const WardrobeScreen({super.key});

  /// The view this screen returns to when filters are cleared.
  ///
  /// Not an empty query: the wardrobe shows what the user still owns, so the
  /// lifecycle filter is the baseline rather than something they applied.
  /// Clearing to a truly empty query would surface everything they have given
  /// away, which is not what "clear filters" means to anyone.
  static const baseline = WardrobeQuery.everyday();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(wardrobeItemsProvider);
    final owned = ref.watch(ownedCountProvider).valueOrNull;
    final selection = ref.watch(wardrobeSelectionProvider);
    final allPackedAway =
        ref.watch(wardrobeQueryProvider) == baseline &&
        (ref.watch(packedAwayCountProvider).valueOrNull ?? 0) > 0;

    // A contextual scaffold rather than extra buttons on the usual one. While
    // you are picking clothes out, search and filters and the two floating
    // buttons are all in the way, and the one thing that matters is how to
    // finish or how to get out.
    if (selection.isNotEmpty) {
      return _SelectionScaffold(
        selection: selection,
        items: items.valueOrNull ?? const [],
      );
    }

    return Scaffold(
      appBar: ReadableAppBar(
        width: wideWidth,
        title: const Text('Wardrobe'),
        actions: [
          _ViewToggle(
            view: ref.watch(wardrobeViewProvider),
            onChanged: (view) =>
                ref.read(wardrobeViewProvider.notifier).state = view,
          ),
          // In the overflow rather than as a fourth icon: it is set once and
          // then forgotten, which is not what the top bar is for.
          _MoreMenu(
            grouping: ref.watch(groupDuplicatesProvider),
            onGrouping: (on) {
              ref.read(groupDuplicatesProvider.notifier).state = on;
              ref.read(expandedGroupsProvider.notifier).state = {};
            },
          ),
          _FilterAction(
            // Counted against the baseline, not against an empty query: the
            // lifecycle filter in `.owned()` is the default view, and badging
            // it as an active filter would show "1" to someone who has set
            // nothing.
            count:
                ref.watch(wardrobeQueryProvider).activeFilterCount +
                (cleanOnly(ref.watch(wardrobeQueryProvider)) ? 1 : 0),
            onPressed: () => showFilterSheet(context),
          ),
          // Up with the other buttons where there is room for a word: floating,
          // it was in the far corner of the window, over the last garment.
          if (isWide(context)) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: 'Add garments',
              child: FilledButton.icon(
                onPressed: () => _chooseHowToAdd(context),
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Add'),
              ),
            ),
            const SizedBox(width: 16),
          ],
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: ReadableBody(
            width: wideWidth,
            child: CappedWidth(
              child: _SearchField(
                query: ref.watch(wardrobeQueryProvider),
                focusRequest: ref.watch(wardrobeSearchRequestProvider),
                onChanged: (text) => ref
                    .read(wardrobeQueryProvider.notifier)
                    .update((q) => q.copyWith(text: text)),
              ),
            ),
          ),
        ),
      ),
      // One button that asks, rather than two unlabelled circles neither of
      // which said what it did without a long press. Sorting a pile of washing
      // used to be a second, labelled button here; it is a laundry job and
      // lives on the Laundry tab now.
      floatingActionButton: isWide(context)
          ? null
          : FloatingActionButton.extended(
              heroTag: 'add-item',
              onPressed: () => _chooseHowToAdd(context),
              tooltip: 'Add garments',
              icon: const Icon(Icons.add_a_photo_outlined),
              // Said in a word, as in the design: a bare camera glyph does not tell
              // a first-time user that this is where the wardrobe gets filled.
              label: const Text('Add'),
            ),
      body: ContentSwitch(
        alignment: Alignment.center,
        child: items.when(
          loading: () => const Center(
            key: ValueKey('loading'),
            child: CircularProgressIndicator(),
          ),
          // Failures are shown, not swallowed. A wardrobe that silently
          // renders as empty when the database cannot be opened is worse
          // than one that says so, because the user's next move is to add
          // everything again.
          error: (error, _) => StatusMessage.failure(
            key: const ValueKey('error'),
            title: 'Could not load your wardrobe',
            error: error,
          ),
          // Whether filters are hiding things is answered by the
          // wardrobe, not by inspecting the query: the default view is
          // `.owned()`, which is a filter in shape but not in meaning, and
          // reading it as one told a first-time user with nothing saved
          // that "no items match the filters you have set".
          data: (list) => list.isEmpty
              ? _EmptyState(
                  key: const ValueKey('empty'),
                  hasItems: (owned ?? 0) > 0,
                  allPackedAway: allPackedAway,
                  ref: ref,
                )
              : Arrive(
                  key: const ValueKey('data'),
                  // What is being shown, not the clothes themselves: a garment
                  // saved or washed should not make the whole wardrobe blink.
                  trigger: (
                    ref.watch(wardrobeQueryProvider),
                    ref.watch(wardrobeViewProvider),
                  ),
                  child: _ItemList(items: list),
                ),
        ),
      ),
    );
  }
}

/// Asks whether this is one garment or a pile.
///
/// The two jobs are different — "I bought a shirt" against "I am setting this
/// app up" — but they are the same verb, so they share a button and the sheet
/// names both in words.
Future<void> _chooseHowToAdd(BuildContext context) async {
  final choice = await showSheet<String>(
    context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      // Scrolls: four options with their explanations are taller than a sheet
      // gets at a large text size.
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Before the photographs are taken, not after they fail to send.
            ServerNeededTile(
              onTap: () => Navigator.pop(context, serverSetupRoute),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('One garment'),
              subtitle: const Text(
                'Photograph it and its care label, and check the reading.',
              ),
              onTap: () => Navigator.pop(context, '/scan'),
            ),
            ListTile(
              leading: const Icon(Icons.checklist_outlined),
              title: const Text('Several garments'),
              subtitle: const Text(
                'Photograph a whole pile first, then submit the lot at once. '
                'No waiting between garments.',
              ),
              onTap: () => Navigator.pop(context, '/scan/bulk'),
            ),
            ListTile(
              leading: const Icon(Icons.grid_view_outlined),
              title: const Text('A few at once'),
              subtitle: const Text(
                'Lay them out, take one photo, and get a garment for each. '
                'Fastest way to record a wardrobe.',
              ),
              onTap: () => Navigator.pop(context, '/scan/spread'),
            ),
            ListTile(
              leading: const Icon(Icons.checkroom_outlined),
              title: const Text('From a photo of me'),
              subtitle: const Text(
                'Use photos of you wearing your clothes. Each piece is cut out '
                'and added.',
              ),
              onTap: () => Navigator.pop(context, '/scan/worn'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );

  if (choice != null && context.mounted) context.push(choice);
}

/// Switches between the grid and the list.
class _ViewToggle extends StatelessWidget {
  const _ViewToggle({required this.view, required this.onChanged});

  final WardrobeView view;
  final ValueChanged<WardrobeView> onChanged;

  @override
  Widget build(BuildContext context) {
    final isGrid = view == WardrobeView.grid;
    return IconButton(
      // The icon shows what tapping *gives you*, not what you are looking at.
      // The other convention leaves people tapping to find out.
      onPressed: () =>
          onChanged(isGrid ? WardrobeView.list : WardrobeView.grid),
      icon: Icon(isGrid ? Icons.view_list_outlined : Icons.grid_view_outlined),
      tooltip: isGrid ? 'Show as a list' : 'Show as a grid',
    );
  }
}

/// The overflow, which currently holds one thing.
class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.grouping, required this.onGrouping});

  final bool grouping;
  final ValueChanged<bool> onGrouping;

  @override
  Widget build(BuildContext context) => PopupMenuButton<void>(
    tooltip: 'More',
    itemBuilder: (_) => [
      CheckedPopupMenuItem(
        checked: grouping,
        onTap: () => onGrouping(!grouping),
        child: const Text('Group identical items'),
      ),
    ],
  );
}

/// The filter button, badged with how many filters are on.
class _FilterAction extends StatelessWidget {
  const _FilterAction({required this.count, required this.onPressed});

  final int count;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      // On the icon and not the button: the button ends at the screen's edge,
      // which cut the number in half.
      icon: Badge.count(
        count: count,
        isLabelVisible: count > 0,
        child: const Icon(Icons.tune),
      ),
      tooltip: 'Filter',
    );
  }
}

class _ItemList extends ConsumerWidget {
  const _ItemList({required this.items, this.showFilters = true});

  final List<WardrobeItem> items;

  /// Whether the quick-filter chips are shown. Off while selecting: filtering
  /// would change what the selection counts.
  final bool showFilters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Counted against the view being looked at: "3 of 13" over what is packed
    // away would be three of the thirteen that are not.
    final packed =
        ref.watch(wardrobeQueryProvider).lifecycleStates.singleOrNull ==
        LifecycleState.stored;
    final owned = ref
        .watch(packed ? packedAwayCountProvider : everydayCountProvider)
        .valueOrNull;
    final theme = Theme.of(context);
    // Not while picking clothes out or looking for something: a notice is for
    // somebody browsing.
    final notice =
        showFilters &&
            ref.watch(wardrobeQueryProvider) == WardrobeScreen.baseline
        ? const CappedWidth(width: readableWidth, child: WardrobeNotice())
        : const SizedBox.shrink();

    return LayoutBuilder(
      builder: (context, constraints) {
        final margin = readableMargin(constraints.maxWidth, content: wideWidth);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (showFilters)
              Padding(padding: margin, child: const _QuickFilters()),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 6) + margin,
              // "12 of 40" rather than "12 items": an unexpectedly short list is
              // otherwise indistinguishable from a small wardrobe, and the user
              // has no way to tell they left a filter on.
              child: Text(
                owned == null || owned == items.length
                    ? '${items.length} ${items.length == 1 ? 'item' : 'items'}'
                    : '${items.length} of $owned items',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(
              child: ref.watch(wardrobeViewProvider) == WardrobeView.grid
                  ? _Grid(items: items, notice: notice, margin: margin)
                  : _List(items: items, notice: notice, margin: margin),
            ),
          ],
        );
      },
    );
  }
}

/// How far the scrollable ends above the bottom edge, so the last row can be
/// scrolled clear of the floating "Add" button.
///
/// The button is 56 high and sits 16 above the bottom of the body; the rest is
/// breathing room, so the last row is fully visible rather than merely not
/// covered.
const double _floatingButtonClearance = 56 + 16 + 24;

/// One-tap filters over the controls that already exist in the filter sheet.
///
/// "All" clears the category and label filters; a category chip narrows to
/// that category alone; "Needs a label" is the sheet's switch of the same
/// name. They write the same [wardrobeQueryProvider] the sheet does, so the
/// filter badge, the count and "Clear filters" all keep agreeing with them.
class _QuickFilters extends ConsumerWidget {
  const _QuickFilters();

  static const _categories = [
    ItemCategory.top,
    ItemCategory.bottom,
    ItemCategory.outerwear,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final query = ref.watch(wardrobeQueryProvider);
    final owned = ref.watch(everydayCountProvider).valueOrNull;
    final notifier = ref.read(wardrobeQueryProvider.notifier);

    final saved = ref.watch(savedFiltersProvider);
    final inUse = saved.where((filter) => filter.query == query).firstOrNull;
    final allOn =
        query.categories.isEmpty &&
        !query.needsCareTagScan &&
        !cleanOnly(query) &&
        inUse == null;
    final packed = ref.watch(packedAwayCountProvider).valueOrNull ?? 0;
    final packedAway =
        query.lifecycleStates.length == 1 &&
        query.lifecycleStates.contains(LifecycleState.stored);

    return FadedEdges(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        // At least a finger tall, and taller when the text is: a fixed height
        // cut large letters off.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            children: [
              ChoiceChip(
                label: Text(owned == null ? 'All' : 'All $owned'),
                selected: allOn && !packedAway,
                onSelected: (_) => notifier.update(
                  (q) => q.copyWith(
                    categories: {},
                    needsCareTagScan: false,
                    lifecycleStates: WardrobeScreen.baseline.lifecycleStates,
                  ),
                ),
              ),
              for (final filter in saved) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: const Icon(Icons.bookmark_outline, size: 18),
                  label: Text(filter.name),
                  selected: filter == inUse,
                  // Tapped again, back to everything: a saved filter is a whole
                  // view, and not one more condition on the last one.
                  onSelected: (on) => notifier.state = on
                      ? filter.query
                      : WardrobeScreen.baseline,
                ),
              ],
              for (final category in _categories) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(category.label),
                  selected:
                      query.categories.length == 1 &&
                      query.categories.contains(category),
                  onSelected: (on) => notifier.update(
                    (q) => q.copyWith(categories: on ? {category} : {}),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Needs a label'),
                selected: query.needsCareTagScan,
                onSelected: (on) =>
                    notifier.update((q) => q.copyWith(needsCareTagScan: on)),
              ),
              // Only once something has been packed away for the season: until
              // then it would be a chip for nothing.
              if (packed > 0 || packedAway) ...[
                const SizedBox(width: 8),
                ChoiceChip(
                  avatar: const Icon(Icons.inventory_2_outlined, size: 18),
                  label: Text('Packed away $packed'),
                  selected: packedAway,
                  onSelected: (on) => notifier.update(
                    (q) => q.copyWith(
                      lifecycleStates: on
                          ? const WardrobeQuery.packedAway().lifecycleStates
                          : WardrobeScreen.baseline.lifecycleStates,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The wardrobe as rows.
class _List extends ConsumerWidget {
  const _List({
    required this.items,
    required this.notice,
    required this.margin,
  });

  final List<WardrobeItem> items;
  final Widget notice;

  /// What is left either side of a page that has stopped spreading.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = _shown(ref, items);
    final selection = ref.watch(wardrobeSelectionProvider);

    Widget tile(_Entry entry) => ItemTile(
      item: entry.item,
      copies: entry.copies,
      selected: selection.contains(entry.item.id),
      // Once you have started picking clothes out, a tap adds to the selection
      // instead of opening the garment. Navigating away mid-selection would
      // throw the selection out, which is not what a tap means any more.
      onTap: selection.isEmpty
          ? () => _open(context, ref, entry)
          : () => _toggleEntry(ref, entry),
      onLongPress: () => _toggleEntry(ref, entry),
    );

    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(padding: margin, child: notice),
        ),
        SliverPadding(
          padding:
              const EdgeInsets.only(bottom: _floatingButtonClearance) + margin,
          sliver: SliverLayoutBuilder(
            builder: (context, box) {
              // Two or three lists side by side in a wide window: one row
              // across it put a garment's mark a hand's width from its name.
              final columns = isWide(context)
                  ? (box.crossAxisExtent /
                            MediaQuery.textScalerOf(context).scale(420))
                        .floor()
                        .clamp(1, 3)
                  : 1;
              return SliverList.separated(
                itemCount: (entries.length / columns).ceil(),
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  indent: columns > 1 ? 16 : 88,
                  endIndent: columns > 1 ? 16 : 0,
                  color: context.rinse.lineSoft,
                ),
                itemBuilder: (context, row) => columns == 1
                    ? tile(entries[row])
                    : Row(
                        children: [
                          for (
                            var i = row * columns;
                            i < (row + 1) * columns;
                            i++
                          )
                            Expanded(
                              child: i < entries.length
                                  ? tile(entries[i])
                                  : const SizedBox.shrink(),
                            ),
                        ],
                      ),
              );
            },
          ),
        ),
      ],
    );
  }
}

/// The wardrobe as a wall of garments.
class _Grid extends ConsumerWidget {
  const _Grid({
    required this.items,
    required this.notice,
    required this.margin,
  });

  final List<WardrobeItem> items;

  /// Scrolls away with the garments, so it never costs them room for long.
  final Widget notice;

  /// What is left either side of a page that has stopped spreading.
  final EdgeInsets margin;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = _shown(ref, items);
    final selection = ref.watch(wardrobeSelectionProvider);
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(padding: margin, child: notice),
        ),
        SliverPadding(
          padding:
              const EdgeInsets.fromLTRB(16, 4, 16, _floatingButtonClearance) +
              margin,
          sliver: SliverLayoutBuilder(
            builder: (context, box) {
              final widest = ref.watch(
                lookProvider.select((look) => look.pictures.widest),
              );
              // Sized by extent rather than a fixed column count, so a tablet
              // gets six columns and neither it nor a phone is special-cased.
              // Worked out here because the cell is a square tile plus the
              // height of the words under it, and that height follows the text
              // size, not the width.
              const gap = 12.0;
              final columns = math.max(
                1,
                (box.crossAxisExtent / (widest + gap)).ceil(),
              );
              final tile =
                  (box.crossAxisExtent - gap * (columns - 1)) / columns;
              return SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: columns,
                  mainAxisSpacing: gap,
                  crossAxisSpacing: gap,
                  mainAxisExtent: tile + ItemCard.captionHeight(context),
                ),
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final entry = entries[index];
                  return ItemCard(
                    item: entry.item,
                    selected: selection.contains(entry.item.id),
                    copies: entry.copies,
                    onTap: selection.isEmpty
                        ? () => _open(context, ref, entry)
                        : () => _toggleEntry(ref, entry),
                    onLongPress: () => _toggleEntry(ref, entry),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

/// One row of the wardrobe: a garment, and how many copies it stands for.
///
/// A group of one and a lone garment are the same thing here, so the list has
/// one kind of row rather than two — which is what keeps selection, tapping and
/// the empty state from each needing a branch.
class _Entry {
  const _Entry({required this.group, required this.expanded});

  final DuplicateGroup group;

  /// Whether this row is a member of an opened group rather than its head.
  final bool expanded;

  WardrobeItem get item => group.representative;

  /// How many garments this row stands for — 1 once the group is opened, so a
  /// member never claims to be the whole group.
  int get copies => expanded ? 1 : group.count;

  List<ItemId> get ids => expanded ? [item.id] : group.ids;
}

/// The rows to draw, with opened groups flattened back into their members.
List<_Entry> _shown(WidgetRef ref, List<WardrobeItem> items) {
  if (!ref.watch(groupDuplicatesProvider)) {
    return [
      for (final item in items)
        _Entry(
          group: DuplicateGroup(signature: item.id.value, items: [item]),
          expanded: true,
        ),
    ];
  }

  final open = ref.watch(expandedGroupsProvider);
  return [
    for (final group in groupDuplicates(items))
      if (group.isMultiple && open.contains(group.signature))
        for (final item in group.items)
          _Entry(
            group: DuplicateGroup(signature: group.signature, items: [item]),
            expanded: true,
          )
      else
        _Entry(group: group, expanded: false),
  ];
}

/// Opens a garment, or opens up a group.
///
/// A collapsed group has no single garment to show — its members have their own
/// histories and their own wear counts, and picking one to stand for the rest
/// would be inventing an answer. So the first tap opens the group and the
/// second opens a garment.
void _open(BuildContext context, WidgetRef ref, _Entry entry) {
  if (entry.copies > 1) {
    final notifier = ref.read(expandedGroupsProvider.notifier);
    notifier.state = {...notifier.state, entry.group.signature};
    return;
  }
  context.push('/item/${entry.item.id.value}');
}

/// Selects or deselects everything a row stands for.
void _toggleEntry(WidgetRef ref, _Entry entry) {
  final notifier = ref.read(wardrobeSelectionProvider.notifier);
  final next = {...notifier.state};
  // All in or all out, judged by the head: half a group selected is a state
  // nothing on this screen can show, so it is not one worth reaching.
  if (next.contains(entry.item.id)) {
    next.removeAll(entry.ids);
  } else {
    next.addAll(entry.ids);
  }
  notifier.state = next;
}

/// Adds [id] to the selection, or takes it back out.
void toggleWardrobeSelection(WidgetRef ref, ItemId id) {
  final notifier = ref.read(wardrobeSelectionProvider.notifier);
  final next = {...notifier.state};
  if (!next.remove(id)) next.add(id);
  notifier.state = next;
}

/// The wardrobe while garments are being picked out.
///
/// Everything a selection cannot use is gone: the navigation bar, the search box, the
/// filter button and both floating buttons. What is left says how many are
/// picked, how to take them all, how to stop, and what to do with them.
class _SelectionScaffold extends ConsumerWidget {
  const _SelectionScaffold({required this.selection, required this.items});

  final Set<ItemId> selection;
  final List<WardrobeItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only what can actually go. `transitionTo` would refuse the rest, so a
    // button counting them would promise a move that silently does nothing.
    final washable = [
      for (final item in items)
        if (selection.contains(item.id) &&
            item.lifecycle == LifecycleState.active)
          item.id,
    ];

    void clear() => ref.read(wardrobeSelectionProvider.notifier).state = {};

    final actions = _SelectionActions(
      onEdit: () async {
        final picked = [
          for (final item in items)
            if (selection.contains(item.id)) item,
        ];
        if (picked.isEmpty) return;
        if (await editSeveral(context, picked)) clear();
      },
      wash: FilledButton.icon(
        onPressed: washable.isEmpty
            ? null
            : () async {
                final laundry = ref.read(laundryControllerProvider);
                await withUndo(
                  context,
                  ids: washable,
                  action: () =>
                      laundry.move(washable, LifecycleState.inLaundry),
                  message: () => washable.length == 1
                      ? '1 garment put in the basket.'
                      : '${washable.length} garments put in the basket.',
                );
                clear();
              },
        icon: const Icon(Icons.local_laundry_service_outlined),
        label: Text(
          washable.isEmpty
              ? 'Nothing to wash here'
              : 'Put ${washable.length} in the wash',
        ),
      ),
    );

    return Scaffold(
      appBar: ReadableAppBar(
        width: wideWidth,
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: clear,
          tooltip: 'Stop selecting',
        ),
        title: Text('${selection.length} selected'),
        actions: [
          TextButton(
            onPressed: () =>
                ref.read(wardrobeSelectionProvider.notifier).state = {
                  for (final item in items) item.id,
                },
            child: const Text('All'),
          ),
          if (isWide(context)) ...[
            const SizedBox(width: 8),
            actions,
            const SizedBox(width: 16),
          ],
        ],
      ),
      body: _ItemList(items: items, showFilters: false),
      bottomNavigationBar: isWide(context)
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: actions,
              ),
            ),
    );
  }
}

/// The basket, which is what picking several is mostly for, and beside it
/// everything else that can be done to them.
class _SelectionActions extends StatelessWidget {
  const _SelectionActions({required this.wash, required this.onEdit});

  final Widget wash;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final edit = FilledButton.tonalIcon(
      onPressed: onEdit,
      icon: const Icon(Icons.edit_outlined),
      label: const Text('Edit'),
    );
    if (isWide(context)) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [edit, const SizedBox(width: 8), wash],
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final large = MediaQuery.textScalerOf(context).scale(1) > 1.4;
        if (large && constraints.maxWidth < 400) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [wash, const SizedBox(height: 8), edit],
          );
        }
        return Row(
          children: [
            Expanded(child: wash),
            const SizedBox(width: 8),
            edit,
          ],
        );
      },
    );
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({
    required this.query,
    required this.onChanged,
    required this.focusRequest,
  });

  final WardrobeQuery query;
  final ValueChanged<String> onChanged;
  final int focusRequest;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final _controller = TextEditingController(text: widget.query.text);
  final _focusNode = FocusNode();

  /// Follows the query when something other than this field changes it.
  ///
  /// The field owns its controller but not the query, and two other controls
  /// reset that query wholesale: "Clear all" in the filter sheet and "Clear
  /// filters" on the empty state. Without this the wardrobe went back to
  /// showing everything while the box still displayed the search that was no
  /// longer being applied — a list that visibly disagrees with the filter
  /// above it.
  ///
  /// Guarded on inequality so it never fights typing: a keystroke updates the
  /// query, which rebuilds this widget with the text it already holds.
  @override
  void didUpdateWidget(_SearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusRequest != widget.focusRequest) {
      _focusNode.requestFocus();
    }
    final text = widget.query.text ?? '';
    if (text != _controller.text) _controller.text = text;
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// The theme's field border with pill corners: the search box is the one
  /// field in the app that is a control rather than a form input.
  InputBorder? _pill(InputBorder? border) => border is OutlineInputBorder
      // An ordinary outline, not the theme's filled border: that one makes
      // room for a label inside the field, and this field has none.
      ? OutlineInputBorder(
          borderSide: border.borderSide,
          borderRadius: BorderRadius.circular(999),
        )
      : border;

  @override
  Widget build(BuildContext context) {
    final fields = Theme.of(context).inputDecorationTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        onChanged: widget.onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search your wardrobe',
          prefixIcon: const Icon(Icons.search),
          isDense: true,
          border: _pill(fields.border),
          enabledBorder: _pill(fields.enabledBorder),
          focusedBorder: _pill(fields.focusedBorder),
          suffixIcon: _controller.text.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  onPressed: () {
                    _controller.clear();
                    widget.onChanged('');
                    setState(() {});
                  },
                ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.hasItems,
    required this.allPackedAway,
    required this.ref,
    super.key,
  });

  /// Whether the user owns anything at all. If they do and the list is still
  /// empty, filters are the reason.
  final bool hasItems;

  final WidgetRef ref;

  /// Whether nothing is filtered out and every garment is in storage. "Clear
  /// filters" would do nothing then, and the chip that shows them is not on
  /// this screen.
  final bool allPackedAway;

  @override
  Widget build(BuildContext context) => allPackedAway
      ? EmptyView(
          icon: Icons.inventory_2_outlined,
          title: 'Everything is packed away',
          message: 'Your clothes are put away for the season.',
          action: TextButton(
            onPressed: () => ref.read(wardrobeQueryProvider.notifier).state =
                const WardrobeQuery.packedAway(),
            child: const Text('Show packed away'),
          ),
        )
      : hasItems
      ? EmptyView(
          icon: Icons.filter_alt_off_outlined,
          title: 'Nothing matches',
          message: 'No items match the filters you have set.',
          action: TextButton(
            onPressed: () => ref.read(wardrobeQueryProvider.notifier).state =
                WardrobeScreen.baseline,
            child: const Text('Clear filters'),
          ),
        )
      : const EmptyView(
          icon: Icons.checkroom_outlined,
          title: 'Your wardrobe is empty',
          message: 'Scan a garment to add the first item.',
          action: ServerSetupButton(),
        );
}
