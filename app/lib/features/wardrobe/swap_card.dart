/// The Wardrobe's "the season has turned" card.
///
/// Shown when the week's forecast is clearly warm or clearly cold
/// ([suggestedSwapSeasonProvider]) and the swap that weather asks for would
/// move something. One tap opens the swap; "Not now" puts the card away for
/// two weeks, long enough for a cold snap in spring to pass.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../widgets/rinse_kit.dart';
import 'seasonal_swap_screen.dart';

/// How long "Not now" puts the card away.
const swapCardSnooze = Duration(days: 14);

/// Until when "Not now" has put the card away; seeded from the settings.
final swapCardSnoozedUntilProvider = StateProvider<DateTime?>(
  (ref) => ref.watch(settingsStoreProvider).swapCardSnoozedUntil,
);

/// The swap the card offers now, or null for no card.
final offeredSwapProvider = Provider<SwapSeason?>((ref) {
  final season = ref.watch(suggestedSwapSeasonProvider);
  if (season == null) return null;
  final owned = ref.watch(ownedItemsProvider).valueOrNull;
  if (owned == null) return null;
  final DateTime? snoozed;
  try {
    snoozed = ref.watch(swapCardSnoozedUntilProvider);
  } on StateError {
    // No settings to remember "Not now" in: a screen built without the app
    // around it, as a test builds the Wardrobe.
    return null;
  }
  if (snoozed != null && DateTime.now().toUtc().isBefore(snoozed)) return null;
  return planSwap(owned, season).isEmpty ? null : season;
});

class SwapCard extends ConsumerWidget {
  const SwapCard({super.key});

  Future<void> _notNow(WidgetRef ref) async {
    final until = DateTime.now().toUtc().add(swapCardSnooze);
    ref.read(swapCardSnoozedUntilProvider.notifier).state = until;
    await ref.read(settingsStoreProvider).setSwapCardSnoozedUntil(until);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final season = ref.watch(offeredSwapProvider);
    if (season == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final cold = season == SwapSeason.cold;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: RinseCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  cold ? Icons.ac_unit : Icons.wb_sunny_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    cold ? 'It is getting colder' : 'It is getting warmer',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              cold
                  ? 'Pack the summer things away and bring the warm ones out?'
                  : 'Pack the winter things away and bring the light ones out?',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  key: const ValueKey('open-swap'),
                  onPressed: () => context.push('/swap'),
                  icon: const Icon(Icons.swap_vert),
                  label: const Text('Seasonal swap'),
                ),
                TextButton(
                  onPressed: () => _notNow(ref),
                  child: const Text('Not now'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
