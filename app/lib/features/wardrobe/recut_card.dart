/// The Wardrobe's one-time offer to re-cut old pictures.
///
/// A cutout is made once and kept, so a garment photographed before the
/// background remover was any good went on showing the ragged cutout it was
/// given then. Settings has always been able to redo them, but nobody looks in
/// Settings to find out why a T-shirt has torn edges, so the offer is made
/// where the edges are.
///
/// Offered while there is an automatic cutout from before [recutBefore] and
/// the wardrobe has not been re-cut since. It asks rather than starting by
/// itself: it changes how the wardrobe looks, and the first cutout on a phone
/// downloads the model.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../widgets/rinse_kit.dart';
import '../settings/cutouts_section.dart';
import 'redo_cutouts_controller.dart';

/// When cutouts stopped keeping pieces of the board, by 0.48.1. A photograph
/// from before then may still carry a cutout made by an older remover.
///
/// Moving this makes the offer again to somebody who answered an earlier one,
/// so the key it is remembered by (`SettingsStore.recutOfferClosed`) moves
/// with it.
final recutBefore = DateTime.utc(2026, 12, 27);

/// Whether [item] shows an automatic cutout that a re-cut could improve.
bool hasOldCutout(WardrobeItem item) {
  if (RedoCutoutsController.skipReason(item) != null) return false;
  final photo = item.photos.displayPhoto!;
  return photo.hasCutout && photo.capturedAt.isBefore(recutBefore);
}

/// How many garments the card would offer to re-cut; 0 for no card.
final oldCutoutCountProvider = Provider<int>((ref) {
  final owned = ref.watch(ownedItemsProvider).valueOrNull;
  if (owned == null) return 0;
  try {
    if (ref.watch(recutOfferClosedProvider)) return 0;
  } on StateError {
    // No settings to remember the answer in: a screen built without the app
    // around it, as a test builds the Wardrobe.
    return 0;
  }
  return owned.where(hasOldCutout).length;
});

class RecutCard extends ConsumerWidget {
  const RecutCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final old = ref.watch(oldCutoutCountProvider);
    final redo = ref.watch(redoCutoutsProvider);
    // On screen while it works and until its result has been read, whichever
    // screen started it.
    if (old == 0 && redo is RedoIdle) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final controller = ref.read(redoCutoutsProvider.notifier);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: RinseCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  Icons.auto_fix_high_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cleaner cutouts',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            switch (redo) {
              RedoRunning() => RedoProgress(
                state: redo,
                onCancel: controller.cancel,
              ),
              RedoFinished() => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(liveRegion: true, child: Text(redoSummary(redo))),
                  TextButton(
                    onPressed: controller.dismiss,
                    child: const Text('Done'),
                  ),
                ],
              ),
              RedoIdle() => Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${old == 1 ? 'One picture was' : '$old pictures were'} '
                    'cut out by an older version. Redo them from the photos '
                    'you already took?',
                    style: theme.textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('recut'),
                        onPressed: controller.run,
                        icon: const Icon(Icons.auto_fix_high_outlined),
                        label: const Text('Redo cutouts'),
                      ),
                      TextButton(
                        onPressed: () => closeRecutOffer(ref.read),
                        child: const Text('No thanks'),
                      ),
                    ],
                  ),
                ],
              ),
            },
          ],
        ),
      ),
    );
  }
}
