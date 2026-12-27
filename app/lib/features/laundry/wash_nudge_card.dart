/// "Down to 2 clean T-shirts", before the drawer is empty.
///
/// Shown where the app opens, on Today and at the top of the Wardrobe. A
/// closed web app cannot say anything, so this is said when it is opened.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../widgets/rinse_kit.dart';
import 'dry_by_card.dart' show dryByClockProvider;
import 'laundry_controller.dart';

/// How long "Not now" puts one nudge away.
const washNudgeSnooze = Duration(days: 2);

final washNudgesSnoozedProvider = StateProvider<Map<String, DateTime>>((ref) {
  try {
    return ref.watch(settingsStoreProvider).washNudgesSnoozed;
  } on StateError {
    // No settings: a screen built without the app around it, as in a test.
    return const {};
  }
});

/// What there is to say about the washing now, most pressing first.
final washNudgesProvider = Provider<List<WashNudge>>((ref) {
  final items = ref.watch(ownedItemsProvider).valueOrNull;
  final plan = ref.watch(laundryPlanProvider).valueOrNull;
  if (items == null || plan == null) return const [];
  final now = ref.watch(dryByClockProvider)();
  final snoozed = ref.watch(washNudgesSnoozedProvider);
  return [
    for (final nudge in washNudges(
      items: items,
      loads: plan.loads,
      capacityKg: ref.watch(washerProvider)?.capacityKg ?? 7,
    ))
      if (!(snoozed[nudge.key]?.isAfter(now) ?? false)) nudge,
  ];
});

(String, String) nudgeWords(WashNudge nudge) => switch (nudge) {
  RunningLow(:final type, :final clean, :final inBasket) => (
    clean == 0
        ? 'No clean ${pluralLabel(type)} left'
        : clean == 1
        ? 'Down to your last clean ${_one(type)}'
        : 'Down to $clean clean ${pluralLabel(type)}',
    '$inBasket in the basket.',
  ),
  FullLoad(:final load) => (
    'Enough for a full load',
    '${load.label}: ${load.itemCount} garments.',
  ),
};

/// Singular, except for what only comes in the plural.
String _one(ItemType type) {
  final label = type.label;
  return switch (type) {
    ItemType.socks || ItemType.tights || ItemType.pajamas =>
      'pair of '
          '${label.toLowerCase()}',
    ItemType.underwear => 'underwear',
    _ when label.startsWith('T-') => label,
    _ => label.toLowerCase(),
  };
}

/// The first nudge there is, or nothing.
class WashNudgeCard extends ConsumerWidget {
  const WashNudgeCard({
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 12),
    super.key,
  });

  final EdgeInsets padding;

  Future<void> _notNow(WidgetRef ref, WashNudge nudge) async {
    final now = ref.read(dryByClockProvider)();
    final notifier = ref.read(washNudgesSnoozedProvider.notifier);
    notifier.state = {
      // Those that are over are let go of here, so the list cannot grow.
      for (final MapEntry(:key, :value) in notifier.state.entries)
        if (value.isAfter(now)) key: value,
      nudge.key: now.add(washNudgeSnooze),
    };
    await ref.read(settingsStoreProvider).setWashNudgesSnoozed(notifier.state);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final nudge = ref.watch(washNudgesProvider).firstOrNull;
    if (nudge == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final (title, detail) = nudgeWords(nudge);

    return Padding(
      padding: padding,
      child: RinseCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.local_laundry_service_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(detail, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton(
                  onPressed: () => context.go('/laundry'),
                  child: const Text('See the loads'),
                ),
                TextButton(
                  onPressed: () => _notNow(ref, nudge),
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
