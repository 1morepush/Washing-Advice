/// Writing to the event log.
///
/// Until now the app had an append-only log, a `WardrobeRecorder`, and a
/// `UsageProjection` — and nothing that ever wrote an event. Every feature
/// resting on wear was therefore inert: cost per wear had no divisor,
/// "never worn" matched everything, "recently worn" sorted nothing, and
/// `isLikelyToBleed` treated every red shirt as brand new forever because
/// `timesWashed` never left zero.
///
/// This is the other half of that design. The log is the truth and the
/// counters on an item are a cache of it, so both writes happen together —
/// which is exactly what `WardrobeRecorder.record` exists to guarantee.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';

class WearRecorder {
  const WearRecorder(this._ref);

  final Ref _ref;

  /// Records that [id] was worn.
  ///
  /// [at] defaults to now but is a parameter because `WardrobeEvent` has
  /// carried `occurredAt` from the start for exactly this reason — people log
  /// yesterday evening's outfit this morning. Hardcoding the clock here made
  /// that impossible and, worse, made every batch of taps look like one
  /// occasion to anything reading the log.
  Future<void> recordWear(ItemId id, {String? occasion, DateTime? at}) async {
    await _recordWear(id, occasion: occasion, at: at);
    _ref.invalidate(wearsProvider);
  }

  Future<void> _recordWear(ItemId id, {String? occasion, DateTime? at}) async {
    await _record(
      ItemWorn(
        id: EventId(_ref.read(idGeneratorProvider).next()),
        itemId: id,
        occurredAt: at ?? DateTime.now(),
        // Always now, even when the wear itself is backdated. This is what
        // sync selects on, and stamping it with the backdated time would put
        // the event behind the push cursor and strand it on this device.
        recordedAt: DateTime.now(),
        occasion: occasion,
      ),
    );
    _ref.invalidate(itemProvider(id));
  }

  /// Records that several items were worn together.
  ///
  /// Every event gets the *same* instant rather than each getting its own
  /// `now`, which is what makes them one occasion to anything reading the log.
  /// Recording them one at a time would still land inside the co-wear window
  /// today, but it would rely on the loop finishing quickly — a correctness
  /// property resting on how fast a for-loop runs is not one worth having.
  Future<void> recordOutfit(
    Iterable<ItemId> ids, {
    String? occasion,
    DateTime? at,
  }) async {
    final instant = at ?? DateTime.now();
    for (final id in ids) {
      await _recordWear(id, occasion: occasion, at: instant);
    }
    // Once for the outfit, not once per garment: the graph is a fold over the
    // whole log, and anything watching it rereads the log on every
    // invalidation. Five garments in an outfit were five rereads.
    _ref.invalidate(wearsProvider);
  }

  /// Records an observed problem with a garment.
  ///
  /// The event is the record, and the item's [ConditionAssessment] is the
  /// projection of it — the same relationship wears and washes have, so it is
  /// kept the same way rather than invented afresh here.
  ///
  /// This is what finally reaches `warrantsGentlerCare`. That rule, and the
  /// fabric-class downgrade beside it, have been written and tested since M1
  /// with nothing in the app able to trigger them: a pilling jumper was
  /// treated exactly like a new one because there was no way to say it was
  /// pilling.
  Future<void> recordCondition(
    ItemId id, {
    required WearType type,
    required WearSeverity severity,
    String? note,
  }) async {
    final now = DateTime.now();
    // Later than anything already reported about this garment. Two reports can
    // fall in one tick of the clock, and a browser's ticks are long; the one
    // just made is the one that says how the garment is now.
    final before = await _ref.read(wardrobeRepositoryProvider).liveById(id);
    final latest = before?.condition.observations.firstOrNull?.observedAt;
    final seenAt = latest == null || now.isAfter(latest)
        ? now
        : latest.add(const Duration(milliseconds: 1));
    final observation = WearObservation(
      type: type,
      severity: severity,
      observedAt: seenAt,
      note: note,
    );

    await _record(
      ConditionObserved(
        id: EventId(_ref.read(idGeneratorProvider).next()),
        itemId: id,
        occurredAt: seenAt,
        recordedAt: now,
        observation: observation,
      ),
    );

    // `WardrobeRecorder` rebuilds usage counters, which is all it knows about;
    // the condition is a different projection and is folded in here. Read back
    // after the append so this builds on whatever the recorder just wrote.
    final item = await _ref.read(wardrobeRepositoryProvider).liveById(id);
    if (item == null) return;

    await _ref
        .read(wardrobeRepositoryProvider)
        .save(
          item.copyWith(
            condition: item.condition.record(observation),
            updatedAt: now,
          ),
        );
    _ref.invalidate(itemProvider(id));
    // A condition report is not a wear, so the co-wear graph is unaffected.
  }

  /// Records that every item in [load] was washed, with the settings used.
  ///
  /// One event per item rather than one per load, because the log is keyed by
  /// item: that is what lets a single garment's history be replayed, and what
  /// makes "how many times have I washed this?" answerable without knowing
  /// which loads it happened to be in.
  ///
  /// The machine's *name* is stored beside its id so the history survives the
  /// user replacing or deleting a machine profile — a wash that happened is a
  /// fact, and it should not become unreadable because they bought a new
  /// washer.
  ///
  /// [followedRecommendation] is what the person at the machine says about
  /// the programme they actually selected; left unsaid, it was the one on the
  /// card, which is the one they pressed Start under.
  Future<void> recordWash(
    LaundryLoad load, {
    bool? followedRecommendation,
  }) async {
    final ids = _ref.read(idGeneratorProvider);
    final washer = _ref.read(washerProvider);
    final dryer = _ref.read(dryerProvider);
    final now = DateTime.now();

    final record = LaundryRecord(
      washedAt: now,
      washerName: washer?.displayName,
      programName: load.washerSetting?.programName,
      temperatureC: load.washerSetting?.temperatureC,
      spinRpm: load.washerSetting?.spinRpm,
      dryerName: dryer?.displayName,
      dryProgramName: load.dryerSetting?.programName,
      loadId: load.id,
      // Recorded so a later version can ask whether the advice actually gets
      // taken, which is the only honest way to find out if it is any good —
      // and a record that can only ever say "yes" is not evidence of that.
      // With no machine set the plan states requirements rather than naming
      // a programme, so there was nothing to follow and nothing is claimed.
      followedRecommendation: load.washerSetting == null
          ? null
          : followedRecommendation ?? true,
    );

    for (final item in load.items) {
      await _record(
        ItemWashed(
          id: EventId(ids.next()),
          itemId: item.id,
          occurredAt: now,
          recordedAt: now,
          record: record,
        ),
      );
      _ref.invalidate(itemProvider(item.id));
    }
  }

  /// Appends an event.
  ///
  /// Silently does nothing for an item that is not in the wardrobe, which is
  /// the case for a pile-scan draft: the garment was washed, but there is no
  /// row to update and no history worth keeping for something the app has
  /// never been told about.
  ///
  /// Does not touch the co-wear graph. That is a fold over wears only, so
  /// only wears make it stale, and the public methods that record them drop it
  /// once per action. Doing it here meant a load of twenty garments reread the
  /// whole log twenty times to learn that nothing had changed.
  Future<void> _record(WardrobeEvent event) =>
      _ref.read(wardrobeRecorderProvider).record(event);
}

final wearRecorderProvider = Provider<WearRecorder>(WearRecorder.new);
