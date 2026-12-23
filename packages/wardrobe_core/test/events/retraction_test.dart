/// Undo: an event that takes others back, in a log that never forgets.
library;

import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  const tee = ItemId('tee');
  final noon = DateTime.utc(2026, 12, 1, 12);

  ItemWorn worn(String id, DateTime at) =>
      ItemWorn(id: EventId(id), itemId: tee, occurredAt: at);

  final undo = LifecycleChanged(
    id: const EventId('undo'),
    itemId: tee,
    occurredAt: noon.add(const Duration(minutes: 1)),
    to: LifecycleState.active,
    retracts: {const EventId('slip')},
  );
  final log = [
    worn('real', noon.subtract(const Duration(days: 3))),
    worn('slip', noon),
    undo,
  ];

  test('a wear taken back no longer counts, and nothing is erased', () async {
    final usage = UsageProjection.forItem(tee, log);
    expect(usage.timesWorn, 1);
    expect(usage.lastWornAt, noon.subtract(const Duration(days: 3)));

    final held = InMemoryEventLog(log);
    expect([for (final w in await held.wears()) w.id.value], ['real']);
    expect(await held.all(), hasLength(3));
  });

  test('a wash taken back leaves the garment as dirty as it was', () {
    final washed = ItemWashed(
      id: const EventId('slip'),
      itemId: tee,
      occurredAt: noon,
      record: LaundryRecord(washedAt: noon),
    );
    final usage = UsageProjection.forItem(tee, [log.first, washed, undo]);

    expect(usage.timesWashed, 0);
    expect(usage.wearsSinceWash, 1);
    expect(LaundryHistoryProjection.forItem(tee, [washed, undo]), isEmpty);
  });

  test(
      'it survives storage, and a version that never heard of it reads a '
      'plain move', () {
    final json = undo.toJson();
    final back = WardrobeEvent.fromJson(json) as LifecycleChanged;
    expect(back.retracts, {const EventId('slip')});
    expect(back.isUndo, isTrue);

    expect(json['type'], 'lifecycleChanged');
    expect(json['to'], 'active');
  });

  test('a wear logged for another day is still a change made today', () async {
    final items = InMemoryWardrobeRepository([
      buildItem(id: 'tee').copyWith(updatedAt: noon),
    ]);
    final recorder = WardrobeRecorder(items: items, events: InMemoryEventLog());
    final today = noon.add(const Duration(days: 1));

    final item = await recorder.record(
      ItemWorn(
        id: const EventId('late'),
        itemId: tee,
        occurredAt: noon.subtract(const Duration(days: 7)),
        recordedAt: today,
      ),
    );

    // Stamped with last week it would sit behind the sync cursor for good.
    expect(item!.updatedAt, today);
  });
}
