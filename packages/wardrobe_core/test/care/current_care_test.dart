/// Care that is about the moment has to move with it.
library;

import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../support/fixtures.dart';

void main() {
  WardrobeItem red({bool withReading = true}) {
    final item = buildItem(
      id: 'red',
      colors: [ItemColor.fromHex('#C01818')],
      usage: const UsageStats.none(),
    ).copyWith(
      careLabel: withReading
          ? Confident(
              const CareConstraint(method: WashMethod.machine, maxTempC: 40),
              confidence: 0.95,
              source: Provenance.tagScan,
            )
          : null,
    );
    return withReading
        ? item.copyWith(care: const CareResolver().forItem(item).profile)
        : item;
  }

  test('a new red shirt washes alone, and stops once its dye has settled',
      () async {
    final items = InMemoryWardrobeRepository([red()]);
    final recorder = WardrobeRecorder(items: items, events: InMemoryEventLog());
    expect(SeparationRules.requiresOwnLoad(red()), isTrue);

    for (var day = 1; day <= 3; day++) {
      final at = DateTime.utc(2026, 1, day);
      await recorder.record(
        ItemWashed(
          id: EventId('wash$day'),
          itemId: const ItemId('red'),
          occurredAt: at,
          record: LaundryRecord(washedAt: at),
        ),
      );
    }

    final now = (await items.byId(const ItemId('red')))!;
    expect(SeparationRules.requiresOwnLoad(now), isFalse);
    // And the label is still the authority on everything else.
    expect(now.care.source, Provenance.tagScan);
    expect(now.care.instructions.wash.method, WashMethod.machine);
  });

  test('a label whose reading was not kept is left as it was', () {
    final old = red(withReading: false);
    expect(old.care.source, Provenance.tagScan);
    expect(identical(old.withCurrentCare(), old), isTrue);
  });
}
