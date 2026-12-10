/// The Wardrobe's weekly "Back up now" card.
///
/// A web app cannot write a file anywhere without a tap, so a backup cannot
/// make itself. This is the nearest thing: once a week at most, and only when
/// the wardrobe has changed since the last one, a card at the top of the
/// Wardrobe offers to make it in one tap. On an iPhone the file goes where
/// Safari's downloads go, which is iCloud Drive unless that was changed.
///
/// When to show it is the core's ([offerBackupCard]). "Later" puts it away for
/// a week. Settings → Backup still has the full controls and the restore.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../widgets/rinse_kit.dart';
import 'backup_controller.dart';

/// Until when "Later" has put the card away; seeded from the settings.
final backupCardSnoozedUntilProvider = StateProvider<DateTime?>(
  (ref) => ref.watch(settingsStoreProvider).backupCardSnoozedUntil,
);

/// The clock the card reads. Overridden in tests.
final backupCardClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Whether the card is shown now.
final showBackupCardProvider = Provider<bool>((ref) {
  final owned = ref.watch(ownedItemsProvider).valueOrNull;
  if (owned == null) return false;
  final DateTime? last;
  final DateTime? snoozed;
  try {
    last = ref.watch(lastBackupAtProvider);
    snoozed = ref.watch(backupCardSnoozedUntilProvider);
  } on StateError {
    // No settings to remember a backup in: a screen built without the app
    // around it, as a test builds the Wardrobe. Nothing to offer then.
    return false;
  }
  return offerBackupCard(
    lastBackupAt: last,
    changedSinceBackup: switch (last) {
      null => true,
      final DateTime at => owned.any((item) => item.updatedAt.isAfter(at)),
    },
    garmentsNow: owned.length,
    now: ref.watch(backupCardClockProvider)().toUtc(),
    snoozedUntil: snoozed,
  );
});

class BackupCard extends ConsumerWidget {
  const BackupCard({super.key});

  Future<void> _later(WidgetRef ref) async {
    final until = ref
        .read(backupCardClockProvider)()
        .toUtc()
        .add(backupCardSnooze);
    ref.read(backupCardSnoozedUntilProvider.notifier).state = until;
    await ref.read(settingsStoreProvider).setBackupCardSnoozedUntil(until);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backup = ref.watch(backupControllerProvider);
    // Kept on screen while a backup it started is being made, so the person
    // sees it finish; it goes once the backup is recorded.
    if (!ref.watch(showBackupCardProvider) && !backup.busy) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);
    final last = ref.watch(lastBackupAtProvider);
    final text = last == null
        ? 'Your wardrobe has never been backed up. A backup is one file with '
              'everything in it, photos included.'
        : 'Your wardrobe has changed since its last backup, '
              '${_ago(last, ref.read(backupCardClockProvider)())}.';

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: RinseCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.backup_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Back up your wardrobe',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(text, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('backup-now'),
                  onPressed: backup.busy
                      ? null
                      : () =>
                            ref.read(backupControllerProvider.notifier).save(),
                  icon: backup.busy
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.download_outlined),
                  label: Text(backup.busy ? 'Backing up…' : 'Back up now'),
                ),
                TextButton(
                  onPressed: backup.busy ? null : () => _later(ref),
                  child: const Text('Later'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// `today`, `yesterday`, `12 days ago`.
String _ago(DateTime then, DateTime now) {
  final days = now.toUtc().difference(then.toUtc()).inDays;
  if (days <= 0) return 'today';
  if (days == 1) return 'yesterday';
  return '$days days ago';
}
