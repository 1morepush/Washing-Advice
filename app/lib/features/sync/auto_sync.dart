/// Syncing without being asked.
///
/// On opening the app, on coming back to it, and a little after something
/// changes. Only for a device that has been linked, and never in the demo:
/// nothing here runs until `main()` calls [AutoSync.start].
///
/// Two things it must not do. It must not chase its own tail: a sync writes
/// garments, which looks exactly like somebody editing them. And it must not
/// nag: a server that is asleep, or a phone with no signal, is an ordinary
/// Tuesday, so a failure waits longer each time and says so only in Settings.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import 'photo_transfer.dart' show PhotoReport;
import 'sync_controller.dart';

/// The clock, so a test can move it.
final autoSyncClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

final autoSyncProvider = Provider<AutoSync>((ref) {
  final auto = AutoSync(ref);
  ref.onDispose(auto.stop);
  return auto;
});

class AutoSync with WidgetsBindingObserver {
  AutoSync(this._ref);

  final Ref _ref;

  /// After opening, so the first screen is drawn before the network is used.
  static const openingDelay = Duration(seconds: 2);

  /// After a change. Long enough that logging a whole outfit is one sync.
  static const settleDelay = Duration(seconds: 8);

  /// Switching between two apps is not a reason to sync each time.
  static const resumeGap = Duration(minutes: 1);

  /// After a failure that trying again will not mend, a resume is allowed to
  /// look again this often: the person may have mended it at the other end.
  static const refusedGap = Duration(hours: 1);

  static const retryDelays = [
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 2),
    Duration(minutes: 5),
    Duration(minutes: 15),
    Duration(minutes: 30),
  ];

  /// After a run that found photographs still to come. The device that has them
  /// sends its garments first, so one that looks in between sees clothes with no
  /// pictures, and nothing on this side will change to make it look again. Only
  /// a few times: the other device may have been put away.
  static const lookAgainDelays = [
    Duration(minutes: 1),
    Duration(minutes: 5),
    Duration(minutes: 15),
  ];

  bool _started = false;
  Timer? _opening;
  Timer? _settling;
  Timer? _retry;
  Timer? _look;
  int _looks = 0;

  int _failures = 0;

  /// The last failure was one that trying again cannot mend.
  bool _refused = false;
  bool _changedMeanwhile = false;
  DateTime? _lastRun;

  /// What was waiting to be sent before the run in progress, and before the
  /// last one that worked. See [_waiting].
  Set<String>? _offering;
  Set<String> _offered = const {};

  bool get _wanted =>
      _started &&
      _ref.read(syncTokenProvider) != null &&
      _ref.read(autoSyncOnProvider);

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    _ref
      // A new key or a new address is a new start: old failures were not its.
      ..listen(syncTokenProvider, (_, _) => _begin())
      ..listen(backendUrlProvider, (_, _) => _begin())
      ..listen(autoSyncOnProvider, (_, _) => _begin())
      ..listen(syncControllerProvider, (_, state) => _onState(state))
      ..listen(ownedItemsProvider, (_, items) {
        if (items.hasValue && !items.isLoading) _onChange();
      });
    _begin();
  }

  void stop() {
    _cancel();
    if (_started) WidgetsBinding.instance.removeObserver(this);
    _started = false;
  }

  void _cancel() {
    _opening?.cancel();
    _settling?.cancel();
    _retry?.cancel();
    _look?.cancel();
    _opening = _settling = _retry = _look = null;
  }

  void _begin() {
    _cancel();
    _failures = 0;
    _looks = 0;
    _refused = false;
    _offered = const {};
    _offering = null;
    if (!_wanted) return;
    final asked = _now();
    _opening = Timer(openingDelay, () {
      // Linking a device syncs at once by itself. Not twice.
      final last = _lastRun;
      if (last == null || last.isBefore(asked)) unawaited(_run());
    });
  }

  DateTime _now() => _ref.read(autoSyncClockProvider)();

  bool get _running => _ref.read(syncControllerProvider) is SyncRunning;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.resumed:
        final last = _lastRun;
        final gap = _refused ? refusedGap : resumeGap;
        if (last == null || _now().difference(last) >= gap) unawaited(_run());
      case AppLifecycleState.hidden:
        // Log what was worn, put the phone away: the commonest few seconds in
        // the app's day, and the wait would outlast them.
        if (_settling?.isActive ?? false) {
          _settling!.cancel();
          unawaited(_runIfWaiting());
        }
      case _:
        break;
    }
  }

  void _onChange() {
    if (!_wanted || _refused) return;
    if (_running) {
      _changedMeanwhile = true;
      return;
    }
    _settling?.cancel();
    _settling = Timer(settleDelay, () => unawaited(_runIfWaiting()));
  }

  void _onState(SyncState state) {
    switch (state) {
      case SyncRunning():
        _lastRun = _now();
        _opening?.cancel();
        _retry?.cancel();
        _look?.cancel();
        _retry = _look = null;
      case SyncDone(:final photos):
        _failures = 0;
        _refused = false;
        if (_offering case final offering?) _offered = offering;
        _offering = null;
        _lookAgainFor(photos);
        if (_changedMeanwhile) {
          _changedMeanwhile = false;
          _onChange();
        }
      case SyncFailed(:final isRetryable):
        _offering = null;
        _changedMeanwhile = false;
        if (!_wanted) return;
        _refused = !isRetryable;
        if (!isRetryable) return;
        final wait = retryDelays[math.min(_failures, retryDelays.length - 1)];
        _failures++;
        _retry?.cancel();
        _retry = Timer(wait, () {
          _retry = null;
          unawaited(_run());
        });
      case SyncOff() || SyncIdle():
        break;
    }
  }

  void _lookAgainFor(PhotoReport photos) {
    // Some arrived, so the other device is at it, and is worth following.
    if (photos.moved > 0) _looks = 0;
    if (photos.elsewhere + photos.unfinished == 0 || !_wanted) return;
    if (_looks >= lookAgainDelays.length) return;
    // Counted when it fires: a run somebody else started puts this off, and is
    // not one of the few.
    _look = Timer(lookAgainDelays[_looks], () {
      _looks++;
      unawaited(_run());
    });
  }

  /// Everything here that the server may not have: each garment and event the
  /// next run would send, with the garment's own time of change.
  ///
  /// This is how a sync's own writes are told from a person's. Garments that
  /// arrived keep the time they were changed on the other device, which is
  /// before this one last sent, so they are not in the set and nothing runs.
  ///
  /// Clocks disagree, though, and a garment stamped by a phone that runs fast
  /// stays in the set however often it is sent. So the set is also compared
  /// with what the last good run already offered, and only something new in it
  /// is a reason to go again.
  Future<Set<String>> _waiting() async {
    final since = _ref.read(settingsStoreProvider).pushedAt;
    final items = await _ref
        .read(wardrobeRepositoryProvider)
        .query(const WardrobeQuery(includeRemoved: true));
    final events = await _ref.read(eventLogProvider).all(recordedSince: since);
    return {
      for (final item in items)
        if (since == null || !item.updatedAt.isBefore(since))
          '${item.id.value}@${item.updatedAt.microsecondsSinceEpoch}',
      for (final event in events) 'event ${event.id.value}',
    };
  }

  Future<void> _runIfWaiting() async {
    // A failure is already being waited out, and it will send this too.
    if (!_wanted || _refused || (_retry?.isActive ?? false)) return;
    try {
      if (_offered.containsAll(await _waiting())) return;
    } on Object catch (error) {
      debugPrint('Washing Advice could not look for changes: $error');
      return;
    }
    await _run();
  }

  Future<void> _run() async {
    if (!_wanted || _running) return;
    try {
      _offering = await _waiting();
      // Asked again: the person may have unlinked while that was being read.
      if (!_started || !_wanted || _running) return;
      _settling?.cancel();
      await _ref.read(syncControllerProvider.notifier).run();
    } on Object catch (error) {
      // `run` turns the failures it knows into a state. Anything else is a
      // fault rather than a lost connection, and repeating it on a timer would
      // only repeat it.
      _offering = null;
      _refused = true;
      debugPrint('Washing Advice could not sync by itself: $error');
    }
  }
}
