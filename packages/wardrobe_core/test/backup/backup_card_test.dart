import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  final now = DateTime.utc(2026, 12, 10, 9);

  bool offer({
    DateTime? last,
    bool changed = true,
    int garments = 10,
    DateTime? snoozedUntil,
  }) =>
      offerBackupCard(
        lastBackupAt: last,
        changedSinceBackup: changed,
        garmentsNow: garments,
        now: now,
        snoozedUntil: snoozedUntil,
      );

  test('asks when there has never been a backup', () {
    expect(offer(), isTrue);
  });

  test('not for a wardrobe that could be added again in minutes', () {
    expect(offer(garments: 2), isFalse);
    expect(offer(garments: 3), isTrue);
  });

  test('a week after the last backup, only if something changed', () {
    final weekAgo = now.subtract(backupCardAfter);
    expect(offer(last: weekAgo), isTrue);
    expect(offer(last: weekAgo, changed: false), isFalse);
    expect(
      offer(last: weekAgo.add(const Duration(minutes: 1))),
      isFalse,
    );
  });

  test('Later puts it away until the snooze runs out', () {
    expect(offer(snoozedUntil: now.add(const Duration(hours: 1))), isFalse);
    expect(offer(snoozedUntil: now), isTrue);
  });
}
