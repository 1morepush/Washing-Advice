/// Saying something was worn, and what happens to it then.
///
/// Every "I wore this" in the app comes through [WearLog.log]: what you wore
/// today, an outfit idea, a saved outfit, the week's plan, the calendar. It
/// records the wear, and puts in the basket only what is due a wash. Jeans on
/// their second wear go back in the wardrobe, where they still are.
library;

import 'package:flutter/material.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../laundry/laundry_controller.dart';
import '../sell/list/listing_clock.dart';
import 'undo.dart';
import 'wear_recorder.dart';

/// What logging a wear did.
final class WearOutcome {
  const WearOutcome({
    this.logged = const [],
    this.basket = const {},
    this.already = const {},
  });

  /// The garments a wear was recorded for.
  final List<ItemId> logged;

  /// Of those, the ones that went in the basket.
  final Set<ItemId> basket;

  /// Garments this day already had a wear for, so none was added.
  final Set<ItemId> already;

  int get kept => logged.length - basket.length;

  /// One sentence for a snackbar: what was recorded and where things are now.
  String get said {
    if (logged.isEmpty) {
      return already.isEmpty
          ? 'Nothing there to record.'
          : 'Already recorded for that day.';
    }
    final where = switch ((basket.length, kept)) {
      (0, 1) => 'Good to wear again.',
      (0, _) => 'All good to wear again.',
      (1, 0) => 'It is in the basket.',
      (_, 0) => 'They are in the basket.',
      (final n, 1) => '$n in the basket, 1 good to wear again.',
      (final n, final rest) => '$n in the basket, $rest good to wear again.',
    };
    return 'Recorded as worn. $where';
  }
}

class WearLog {
  const WearLog(this._ref);

  final Ref _ref;

  /// Records [ids] as worn together at [at], and moves what is due a wash.
  ///
  /// [wash] and [keep] are the answers a person gave by hand, and win over
  /// what the wear counts say. A garment already logged that day is not logged
  /// again: now that jeans stay in the wardrobe after being worn, tapping
  /// "Wearing this" twice would otherwise count one day as two.
  Future<WearOutcome> log(
    Iterable<ItemId> ids, {
    String? occasion,
    DateTime? at,
    Set<ItemId> wash = const {},
    Set<ItemId> keep = const {},
  }) async {
    final instant = at ?? _ref.read(listingClockProvider)();
    final asked = ids.toSet();
    final already = await wornOn(CalendarDate.of(instant.toLocal()), asked);
    final toLog = [
      for (final id in asked)
        if (!already.contains(id)) id,
    ];
    if (toLog.isEmpty) return WearOutcome(already: already);

    await _ref
        .read(wearRecorderProvider)
        .recordOutfit(toLog, occasion: occasion, at: instant);

    // Read back, so that the count is the log's: a wear written down for last
    // week, before the last wash, makes nothing dirty today.
    final items = await _ref.read(wardrobeRepositoryProvider).byIds(toLog);
    final basket = {
      for (final item in items)
        if (item.lifecycle == LifecycleState.active &&
            (wash.contains(item.id) ||
                !keep.contains(item.id) && item.isDueForWash))
          item.id,
    };
    if (basket.isNotEmpty) {
      await _ref
          .read(laundryControllerProvider)
          .move(basket, LifecycleState.inLaundry);
    }
    return WearOutcome(
      logged: [for (final item in items) item.id],
      basket: basket,
      already: already,
    );
  }

  /// Which of [ids] have a wear recorded on [day].
  Future<Set<ItemId>> wornOn(CalendarDate day, Iterable<ItemId> ids) async {
    final log = _ref.read(eventLogProvider);
    return {
      for (final id in ids)
        if (withoutRetracted(await log.forItem(id)).any(
          (event) =>
              event is ItemWorn &&
              CalendarDate.of(event.occurredAt.toLocal()) == day,
        ))
          id,
    };
  }
}

/// Runs [action], which logs a wear of [ids], and says what it did with an Undo
/// beside it.
Future<void> wearWithUndo(
  BuildContext context, {
  required Iterable<ItemId> ids,
  required Future<WearOutcome> Function() action,
  Future<void> Function()? alsoUndo,
}) {
  var outcome = const WearOutcome();
  return withUndo(
    context,
    ids: ids,
    action: () async => outcome = await action(),
    alsoUndo: alsoUndo,
    message: () => outcome.said,
  );
}

final wearLogProvider = Provider<WearLog>(WearLog.new);
