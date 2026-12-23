/// The washes that are running, kept through a restart and said when done.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import 'dry_by_card.dart' show dryByClockProvider;
import 'evening_nudge.dart' show nudgesProvider;

const washDone = (
  title: 'The wash is done',
  body: 'Hang it up now, before it creases.',
  route: '/laundry?pile=washing',
);

/// What was running when the app was last closed.
///
/// Handed in at startup, like the appearance and the look, so that the shell
/// can ask what is running without every test of a screen needing a store.
final savedWashTimersProvider = Provider<List<WashTimer>>((ref) => const []);

final washTimersProvider =
    StateNotifierProvider<WashTimersController, List<WashTimer>>(
      (ref) => WashTimersController(ref, ref.watch(savedWashTimersProvider)),
    );

class WashTimersController extends StateNotifier<List<WashTimer>> {
  WashTimersController(this._ref, super.state);

  final Ref _ref;

  static const step = Duration(minutes: 5);

  /// The timer [load] would get if it were started now.
  WashTimer timerFor(LaundryLoad load) => WashTimer(
    id: _ref.read(idGeneratorProvider).next(),
    startedAt: _ref.read(dryByClockProvider)(),
    runsFor: washLengthOf(load),
    itemIds: [for (final item in load.items) item.id],
    programme: load.washerSetting?.programName,
  );

  Future<void> add(WashTimer timer) async {
    await _keep([...state, timer]);
    await _remind(timer);
  }

  /// Moves when [id] is done, for a machine that takes longer than the usual.
  /// Never to before the wash began.
  Future<void> adjust(String id, Duration by) async {
    WashTimer? moved;
    final next = [
      for (final timer in state)
        if (timer.id == id && timer.runsFor + by > Duration.zero)
          moved = timer.copyWith(runsFor: timer.runsFor + by)
        else
          timer,
    ];
    if (moved == null) return;
    await _keep(next);
    await _remind(moved);
  }

  Future<void> remove(String id) async {
    for (final timer in state) {
      if (timer.id == id) await _cancel(timer);
    }
    await _keep([
      for (final timer in state)
        if (timer.id != id) timer,
    ]);
  }

  /// Drops the timers whose garments have all left the machine.
  ///
  /// Read straight from the wardrobe and not from the pile on screen, which
  /// can be a moment behind the move that prompted this.
  Future<void> tidy() async {
    final wardrobe = _ref.read(wardrobeRepositoryProvider);
    for (final timer in [...state]) {
      final items = await wardrobe.byIds(timer.itemIds);
      if (!mounted) return;
      if (items.any((i) => i.lifecycle == LifecycleState.beingWashed)) continue;
      await remove(timer.id);
    }
  }

  /// Turns reminders on or off, for what is running and for what comes later.
  /// False when they were wanted and the phone would not allow them.
  Future<bool> setReminding(bool on) async {
    final nudges = _ref.read(nudgesProvider);
    final allowed = !on || await nudges.requestPermission();
    final settings = _ref.read(settingsStoreProvider);
    await settings.setWashReminder(on && allowed);
    for (final timer in state) {
      on && allowed ? await _schedule(timer) : await _cancel(timer);
    }
    return allowed;
  }

  Future<void> _remind(WashTimer timer) async {
    final nudges = _ref.read(nudgesProvider);
    if (!nudges.isSupported) return;
    final settings = _ref.read(settingsStoreProvider);
    if (!settings.washReminder) return;
    // Asked when the first wash starts, which is when the question makes
    // sense. A no is remembered, so it is asked once.
    if (!await nudges.requestPermission()) {
      await settings.setWashReminder(false);
      return;
    }
    await _schedule(timer);
  }

  Future<void> _schedule(WashTimer timer) async {
    if (timer.isDone(_ref.read(dryByClockProvider)())) return _cancel(timer);
    await _ref
        .read(nudgesProvider)
        .scheduleOnce(
          id: _nudgeId(timer),
          at: timer.doneAt,
          title: washDone.title,
          body: washDone.body,
          route: washDone.route,
        );
  }

  Future<void> _cancel(WashTimer timer) async {
    final nudges = _ref.read(nudgesProvider);
    if (nudges.isSupported) await nudges.cancelOnce(_nudgeId(timer));
  }

  Future<void> _keep(List<WashTimer> timers) async {
    if (!mounted) return;
    state = timers;
    await _ref.read(settingsStoreProvider).setWashTimers(timers);
  }

  /// A platform notification is named by a 32-bit number. The second it was
  /// started, kept clear of the small numbers fixed reminders use.
  static int _nudgeId(WashTimer timer) =>
      1000 + timer.startedAt.millisecondsSinceEpoch ~/ 1000 % 1000000000;
}

/// "6:40 PM", or "18:40" where the phone says it that way.
String clockTime(BuildContext context, DateTime at) => MaterialLocalizations.of(
  context,
).formatTimeOfDay(TimeOfDay.fromDateTime(at.toLocal()));
