/// Saying what you wore, in as few taps as the answer allows.
///
/// A grid rather than a list, because the question is one of recognition — you
/// are looking for the shirt you had on, and a picture answers that faster
/// than a name does. Everything is sized for a thumb at the end of a day: big
/// targets, no search to type into, no per-garment screen to open.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/theme.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/motion.dart';
import '../../widgets/occasion_picker.dart';
import '../../widgets/photo_viewer.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/status_message.dart';
import '../calendar/calendar_providers.dart';
import '../calendar/calendar_words.dart';
import '../history/wear_log.dart';
import 'worn_today_controller.dart';
import '../wardrobe/wardrobe_screen.dart' show groupDuplicatesProvider;
import '../../widgets/wide_layout.dart';

class WornTodayScreen extends ConsumerStatefulWidget {
  const WornTodayScreen({this.day, super.key});

  /// The day to write down, when it is not today.
  final CalendarDate? day;

  @override
  ConsumerState<WornTodayScreen> createState() => _WornTodayScreenState();
}

class _WornTodayScreenState extends ConsumerState<WornTodayScreen> {
  @override
  void initState() {
    super.initState();
    if (widget.day case final CalendarDate day) {
      Future.microtask(() {
        if (mounted) {
          ref.read(wornTodayControllerProvider.notifier).setDay(day);
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(wornTodayControllerProvider);
    final controller = ref.read(wornTodayControllerProvider.notifier);
    final theme = Theme.of(context);
    final today = ref.watch(calendarTodayProvider);
    final isToday = state.day == today;

    if (state.done case final WearOutcome done) {
      return Scaffold(
        appBar: ReadableAppBar(
          title: Text(wornTitle(state.day, today)),
          width: wideWidth,
        ),
        body: Reveal(
          child: WornDone(
            outcome: done,
            day: state.day,
            today: today,
            onUndo: controller.undo,
          ),
        ),
      );
    }

    final chosen = state.selected.length;
    final tiles = _tiles(state, grouping: ref.watch(groupDuplicatesProvider));

    return Scaffold(
      appBar: ReadableAppBar(
        title: Text(wornTitle(state.day, today)),
        width: wideWidth,
      ),
      body: ReadableBody(
        width: wideWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _DayRow(
              day: state.day,
              today: today,
              onChanged: controller.setDay,
              onPhoto: () => context.push(
                isToday
                    ? '/laundry/worn/photo'
                    : '/laundry/worn/photo?day=${dateSlug(state.day)}',
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  state.candidates.isEmpty && state.already.isEmpty
                      ? 'Nothing in the wardrobe to pick from.'
                      : state.already.isEmpty
                      ? 'Tap what you had on. What you usually wear together '
                            'comes to the top.'
                      : 'Already down for ${isToday ? 'today' : 'this day'}: '
                            '${_names(state.already)}. Tap anything else you '
                            'had on.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const pad = 16.0;
                  const gap = 12.0;
                  // Thumb-sized on a phone; in a wide window there is room to see
                  // which of two navy jumpers it is.
                  final maxExtent = isWide(context) ? 172.0 : 130.0;
                  final inner = math.max(0.0, constraints.maxWidth - 2 * pad);
                  final columns = math.max(
                    1,
                    (inner / (maxExtent + gap)).ceil(),
                  );
                  final tile = (inner - gap * (columns - 1)) / columns;
                  final scaler = MediaQuery.textScalerOf(context);
                  // Square tile + one line of name + one optional reason line,
                  // measured at the active text scale so 200% text never clips.
                  final caption =
                      6 + scaler.scale(13) * 1.45 + scaler.scale(12) * 1.45 + 2;
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(pad, 0, pad, 16),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 14,
                      crossAxisSpacing: gap,
                      mainAxisExtent: tile + caption,
                    ),
                    itemCount: tiles.length,
                    itemBuilder: (context, index) {
                      final (candidate, copies) = tiles[index];
                      return _Candidate(
                        candidate: candidate,
                        copies: copies,
                        chosen: state.selected.contains(candidate.item.id),
                        onTap: () => controller.toggle(candidate.item.id),
                      );
                    },
                  );
                },
              ),
            ),
            // Opaque footer with a top hairline so garment tiles don't bleed
            // behind the rounded pill button corners as the grid scrolls.
            DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                border: Border(
                  top: BorderSide(color: theme.colorScheme.outlineVariant),
                ),
              ),
              child: SafeArea(
                top: false,
                child: _Footer(
                  // Only once something is picked. Before that it is a
                  // question about nothing, standing between somebody tired and
                  // their clothes.
                  questions: [
                    if (chosen > 0) ...[
                      _Places(state: state, onChange: controller.changePlace),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: OccasionPicker(
                          selected: state.occasion,
                          onChanged: controller.setOccasion,
                        ),
                      ),
                    ],
                  ],
                  button: FilledButton.icon(
                    onPressed: chosen == 0 || state.saving
                        ? null
                        : controller.commit,
                    icon: const Icon(Icons.checkroom_outlined),
                    // Says how many go in the basket, because that half is
                    // no longer all of them.
                    label: Text(
                      chosen == 0
                          ? 'Pick what you wore'
                          : logLabel(
                              chosen,
                              state.picked.where(state.goesToBasket).length,
                            ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _names(List<WardrobeItem> items) => items.length > 3
      ? '${items.length} garments'
      : [for (final item in items) item.displayName].join(', ');
}

/// What to ask about the garments picked, and the button that logs them: under
/// each other on a phone, and the button at the end of the questions where there
/// is width for both.
class _Footer extends StatelessWidget {
  const _Footer({required this.questions, required this.button});

  final List<Widget> questions;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    final asked = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: questions,
    );
    const padding = EdgeInsets.fromLTRB(16, 10, 16, 12);
    if (isWide(context)) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: asked),
          Flexible(
            flex: 0,
            child: Padding(padding: padding, child: button),
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        asked,
        Padding(padding: padding, child: button),
      ],
    );
  }
}

/// "Log 3, 1 to the basket".
String logLabel(int picked, int toBasket) => toBasket == 0
    ? 'Log $picked as worn'
    : toBasket == picked
    ? 'Log $picked, into the basket'
    : 'Log $picked, $toBasket to the basket';

String wornTitle(CalendarDate day, CalendarDate today) =>
    day == today ? 'Worn today' : 'What you wore';

/// Which day this is about, and the way to answer it with a photo.
class _DayRow extends StatelessWidget {
  const _DayRow({
    required this.day,
    required this.today,
    required this.onChanged,
    required this.onPhoto,
  });

  final CalendarDate day;
  final CalendarDate today;
  final ValueChanged<CalendarDate> onChanged;
  final VoidCallback onPhoto;

  Future<void> _pick(BuildContext context) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(day.year, day.month, day.day),
      firstDate: DateTime(today.year - 5),
      lastDate: DateTime(today.year, today.month, today.day),
      helpText: 'Which day?',
    );
    if (picked != null) onChanged(CalendarDate.of(picked));
  }

  @override
  Widget build(BuildContext context) {
    final yesterday = today.plusDays(-1);
    final other = day != today && day != yesterday;
    return FadedEdges(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(
          children: [
            for (final (label, date) in [
              ('Today', today),
              ('Yesterday', yesterday),
            ]) ...[
              ChoiceChip(
                label: Text(label),
                selected: day == date,
                onSelected: (_) => onChanged(date),
              ),
              const SizedBox(width: 8),
            ],
            ChoiceChip(
              label: Text(other ? dayTitle(day, relativeTo: today) : 'Earlier'),
              selected: other,
              onSelected: (_) => _pick(context),
            ),
            const SizedBox(width: 8),
            ActionChip(
              avatar: const Icon(Icons.camera_alt_outlined, size: 18),
              // Short, so that all four fit beside each other on a phone.
              label: const Text('Photo'),
              tooltip: 'From a photo',
              onPressed: onPhoto,
            ),
          ],
        ),
      ),
    );
  }
}

/// Where each picked garment goes once it is logged: the basket, or back in the
/// wardrobe for another wear. One tap changes it.
class _Places extends StatelessWidget {
  const _Places({required this.state, required this.onChange});

  final WornTodayState state;
  final ValueChanged<ItemId> onChange;

  static String _place(WardrobeItem item, {required bool basket}) {
    if (basket) return 'basket';
    if (item.lifecycle != LifecycleState.active) return 'in the wash already';
    final limit = item.wearLimit;
    final wear = item.usage.wearsSinceWash + 1;
    return limit == null || wear > limit ? 'stays' : 'wear $wear of $limit';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            'Ticked goes in the basket. Tap to change.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        FadedEdges(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                for (final item in state.picked)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(
                        '${item.displayName} · '
                        '${_place(item, basket: state.goesToBasket(item))}',
                      ),
                      selected: state.goesToBasket(item),
                      onSelected: item.lifecycle == LifecycleState.active
                          ? (_) => onChange(item.id)
                          : null,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// What was logged and where it all is now. Shared with the photo way in.
class WornDone extends StatelessWidget {
  const WornDone({
    required this.outcome,
    required this.day,
    required this.today,
    required this.onUndo,
    super.key,
  });

  final WearOutcome outcome;
  final CalendarDate day;
  final CalendarDate today;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final basket = outcome.basket.length;
    final logged = outcome.logged.length;
    return StatusMessage(
      icon: Icons.check_circle_outline,
      title: logged == 1 ? '1 garment logged' : '$logged garments logged',
      detail: [
        day == today
            ? 'Worn today.'
            : 'Worn on ${dayTitle(day, relativeTo: today)}.',
        if (basket > 0)
          basket == logged
              ? 'In the basket, ready for the next wash.'
              : '$basket in the basket.',
        if (outcome.kept > 0)
          outcome.kept == logged
              ? 'Still good to wear again.'
              : '${outcome.kept} still good to wear again.',
      ].join(' '),
      action: Wrap(
        spacing: 8,
        runSpacing: 8,
        alignment: WrapAlignment.center,
        children: [
          TextButton(onPressed: onUndo, child: const Text('Undo')),
          FilledButton(
            onPressed: () => context.go('/laundry'),
            child: const Text('Done'),
          ),
        ],
      ),
    );
  }
}

/// The tiles to draw: one for a set of identical garments, not one each.
///
/// Six pairs of the same shorts filled the first screen with one question
/// asked six times. A set shows as one tile until it is tapped; then that one
/// is ticked and the rest of the set shows beside it, so two pairs of the same
/// socks can still both be logged. Which of the six it was does not matter,
/// since nothing about them differs.
List<(WornCandidate, int)> _tiles(
  WornTodayState state, {
  required bool grouping,
}) {
  if (!grouping) return [for (final one in state.candidates) (one, 1)];

  final groups = groupDuplicates([
    for (final candidate in state.candidates) candidate.item,
  ]);
  final setOf = {
    for (final group in groups)
      for (final id in group.ids) id: group,
  };
  final shown = <String>{};
  final tiles = <(WornCandidate, int)>[];
  for (final candidate in state.candidates) {
    final group = setOf[candidate.item.id]!;
    if (state.selected.contains(candidate.item.id)) {
      tiles.add((candidate, 1));
    } else if (shown.add(group.signature)) {
      final left = group.ids.where((id) => !state.selected.contains(id));
      tiles.add((candidate, left.length));
    }
  }
  return tiles;
}

class _Candidate extends StatelessWidget {
  const _Candidate({
    required this.candidate,
    required this.copies,
    required this.chosen,
    required this.onTap,
  });

  final WornCandidate candidate;

  /// How many identical garments this tile stands for.
  final int copies;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rinse = context.rinse;
    final item = candidate.item;

    return Semantics(
      button: true,
      selected: chosen,
      child: Pressable(
        child: InkWell(
          onTap: onTap,
          borderRadius: rinse.tileBorderRadius,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The picked state is the accent ring round the well plus a tick,
              // not a coloured card: soft and quiet until it matters.
              Expanded(
                child: GarmentWell(
                  selected: chosen,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ClipRRect(
                          borderRadius: rinse.tileBorderRadius,
                          child: EnlargeOnTap(
                            item: item,
                            onLongPress: true,
                            child: ItemThumbnail(
                              item: item,
                              size: double.infinity,
                            ),
                          ),
                        ),
                      ),
                      if (chosen)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: theme.colorScheme.primary,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(2),
                              child: Icon(
                                Icons.check,
                                size: 14,
                                color: theme.colorScheme.onPrimary,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.displayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              // Only on the garments the co-wear graph lifted. A reason shown on
              // every tile would be noise; shown on the ones that just moved, it
              // is the difference between a helpful reorder and a list that
              // shuffles itself for no visible cause.
              if (copies > 1 && !candidate.wornWithPicked)
                Text(
                  '$copies the same',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (candidate.wornWithPicked)
                Text(
                  'usually worn together',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: context.rinse.textAccent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
