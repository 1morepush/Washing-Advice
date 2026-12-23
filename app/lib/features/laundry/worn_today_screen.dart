/// Saying what you wore, in as few taps as the answer allows.
///
/// A grid rather than a list, because the question is one of recognition — you
/// are looking for the shirt you had on, and a picture answers that faster
/// than a name does. Everything is sized for a thumb at the end of a day: big
/// targets, no search to type into, no per-garment screen to open.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/theme.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/occasion_picker.dart';
import '../../widgets/photo_viewer.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/status_message.dart';
import 'worn_today_controller.dart';
import '../wardrobe/wardrobe_screen.dart' show groupDuplicatesProvider;

class WornTodayScreen extends ConsumerWidget {
  const WornTodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wornTodayControllerProvider);
    final controller = ref.read(wornTodayControllerProvider.notifier);
    final theme = Theme.of(context);

    if (state.isDone) {
      return Scaffold(
        appBar: AppBar(title: const Text('Worn today')),
        body: StatusMessage(
          icon: Icons.check_circle_outline,
          title: state.saved == 1
              ? '1 garment in the basket'
              : '${state.saved} garments in the basket',
          detail: 'Logged as worn today, and ready for the next wash.',
          action: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              TextButton(onPressed: controller.undo, child: const Text('Undo')),
              FilledButton(
                onPressed: () => context.go('/laundry'),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      );
    }

    final chosen = state.selected.length;
    final tiles = _tiles(state, grouping: ref.watch(groupDuplicatesProvider));

    return Scaffold(
      appBar: AppBar(title: const Text('Worn today')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
            child: Text(
              state.candidates.isEmpty
                  ? 'Nothing in the wardrobe to put in the basket.'
                  : 'Tap what you had on. The list reorders as you go — what '
                        'you usually wear together comes to the top.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: () => context.push('/laundry/worn/photo'),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('From a photo'),
              ),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                maxCrossAxisExtent: 130,
                mainAxisSpacing: 14,
                crossAxisSpacing: 12,
                childAspectRatio: 0.8,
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
            ),
          ),
          // Only once something is picked. Before that it is a question about
          // nothing, standing between somebody tired and their clothes.
          if (chosen > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: OccasionPicker(
                selected: state.occasion,
                onChanged: controller.setOccasion,
              ),
            ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: chosen == 0 || state.saving
                      ? null
                      : controller.commit,
                  icon: const Icon(Icons.local_laundry_service_outlined),
                  // Names both halves of what happens, because one of them is
                  // invisible: the garment moving is obvious, the wear being
                  // recorded is not, and it is the half that feeds cost per
                  // wear and everything downstream of it.
                  label: Text(
                    chosen == 0
                        ? 'Pick what you wore'
                        : chosen == 1
                        ? 'Log 1 and put it in the basket'
                        : 'Log $chosen and put them in the basket',
                  ),
                ),
              ),
            ),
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
                          child: ItemThumbnail(item: item, size: 120),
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
    );
  }
}
