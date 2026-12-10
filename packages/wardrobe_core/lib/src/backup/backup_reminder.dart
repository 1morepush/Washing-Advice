/// When to mention that there is no recent backup.
///
/// Said quietly, on the settings screen, to the person who is already there.
/// It is never a notification: a wardrobe that nags is one people stop
/// opening, and the cost of not being told is only ever a missing line of text.
library;

enum BackupNudge {
  /// Nothing to say.
  none,

  /// There is a wardrobe and never has been a backup of it.
  neverBackedUp,

  /// The last backup is old, and the wardrobe has grown since.
  outOfDate,
}

/// How old a backup has to be before it is worth a mention.
const Duration backupStaleAfter = Duration(days: 30);

/// Whether to nudge, and about what.
///
/// [garmentsNow] and [garmentsAtLastBackup] count the same thing — the
/// garments the person owns — so growth means something. A backup that is
/// over a month old but of a wardrobe that has not changed size is not out of
/// date in any way worth interrupting for, so says nothing; the line showing
/// when it was made is still there for anyone who wants to look.
///
/// An empty wardrobe has nothing to lose and gets no nudge.
BackupNudge backupNudge({
  required DateTime? lastBackupAt,
  required int? garmentsAtLastBackup,
  required int garmentsNow,
  required DateTime now,
}) {
  if (garmentsNow <= 0) return BackupNudge.none;
  if (lastBackupAt == null) return BackupNudge.neverBackedUp;

  final old = now.difference(lastBackupAt) > backupStaleAfter;
  final grown = garmentsNow > (garmentsAtLastBackup ?? 0);
  return old && grown ? BackupNudge.outOfDate : BackupNudge.none;
}

/// How long after a backup the Wardrobe's card may offer another.
const Duration backupCardAfter = Duration(days: 7);

/// How long "Later" puts the card away for.
const Duration backupCardSnooze = Duration(days: 7);

/// Whether the Wardrobe shows its one-tap "Back up now" card.
///
/// A web app cannot save a file anywhere without a tap, so a backup cannot
/// happen by itself; this is the nearest thing. It asks once a week at most,
/// and only when there is something new to lose:
///
/// * never for a wardrobe of fewer than [minimumGarments], which a person
///   could add again in a few minutes;
/// * not while [snoozedUntil] is in the future ("Later");
/// * always when there has never been a backup;
/// * otherwise when the last backup is at least [backupCardAfter] old *and*
///   the wardrobe has changed since ([changedSinceBackup]: a garment added,
///   edited, worn or washed after it was made).
bool offerBackupCard({
  required DateTime? lastBackupAt,
  required bool changedSinceBackup,
  required int garmentsNow,
  required DateTime now,
  DateTime? snoozedUntil,
  int minimumGarments = 3,
}) {
  if (garmentsNow < minimumGarments) return false;
  if (snoozedUntil != null && now.isBefore(snoozedUntil)) return false;
  if (lastBackupAt == null) return true;
  return changedSinceBackup && now.difference(lastBackupAt) >= backupCardAfter;
}
