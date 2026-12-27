/// Taking back the last tap.
///
/// Everything that moves a garment or records a wear is one tap, and until now
/// none of them could be taken back: a slip on "Wearing this" put clean
/// clothes in the basket and counted a wear that never happened, for good.
///
/// [UndoRecorder.track] wraps an action and notes, per garment, where it was
/// and which events the action added. [UndoRecorder.undo] puts each one back
/// with a single event that names those as taken back
/// ([LifecycleChanged.retracts]), and recounts it. Nothing is erased, so sync,
/// backups and older versions all still read the history.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';

/// What one action did to one garment.
typedef _Change = ({
  LifecycleState before,
  LifecycleState after,
  Set<EventId> events,
});

/// An action that has happened and can be taken back.
final class Undoable {
  const Undoable._(this._changes, this._alsoUndo);

  final Map<ItemId, _Change> _changes;
  final Future<void> Function()? _alsoUndo;

  /// The garments the action changed.
  Iterable<ItemId> get ids => _changes.keys;

  /// Whether the action changed anything there is to take back.
  bool get isEmpty => _changes.isEmpty;
}

class UndoRecorder {
  const UndoRecorder(this._ref);

  final Ref _ref;

  /// Runs [action], which may move or log [ids], and returns how to undo it.
  ///
  /// [alsoUndo] puts back anything the action changed that is not a garment,
  /// such as a saved outfit's own count.
  Future<Undoable> track(
    Iterable<ItemId> ids,
    Future<void> Function() action, {
    Future<void> Function()? alsoUndo,
  }) async {
    final items = _ref.read(wardrobeRepositoryProvider);
    final log = _ref.read(eventLogProvider);

    final before = <ItemId, (LifecycleState, Set<EventId>)>{};
    for (final id in ids.toSet()) {
      final item = await items.liveById(id);
      if (item == null) continue;
      before[id] = (
        item.lifecycle,
        {for (final event in await log.forItem(id)) event.id},
      );
    }

    await action();

    final changes = <ItemId, _Change>{};
    for (final MapEntry(key: id, value: (state, held)) in before.entries) {
      final item = await items.liveById(id);
      if (item == null) continue;
      final added = {
        for (final event in await log.forItem(id))
          if (!held.contains(event.id)) event.id,
      };
      if (added.isEmpty) continue;
      changes[id] = (before: state, after: item.lifecycle, events: added);
    }
    return Undoable._(changes, alsoUndo);
  }

  /// Takes [done] back.
  ///
  /// A garment that has moved on since is left where it is, but what the
  /// action recorded about it still stops counting.
  Future<void> undo(Undoable done) async {
    final items = _ref.read(wardrobeRepositoryProvider);
    final recorder = _ref.read(wardrobeRecorderProvider);
    final now = DateTime.now();

    for (final MapEntry(key: id, value: change) in done._changes.entries) {
      final item = await items.liveById(id);
      if (item == null) continue;
      final to = item.lifecycle == change.after
          ? change.before
          : item.lifecycle;
      final moved = item.transitionTo(to, at: now);
      if (moved == null) continue;
      await items.save(moved);
      await recorder.record(
        LifecycleChanged(
          id: EventId(_ref.read(idGeneratorProvider).next()),
          itemId: id,
          occurredAt: now,
          recordedAt: now,
          to: to,
          retracts: change.events,
        ),
      );
      _ref.invalidate(itemProvider(id));
    }
    await done._alsoUndo?.call();
    _ref.invalidate(wearsProvider);
  }
}

final undoRecorderProvider = Provider<UndoRecorder>(UndoRecorder.new);

/// How long "Undo" stays on screen.
const undoWindow = Duration(seconds: 7);

/// Runs [action] over [ids], then says [message] with an Undo beside it.
///
/// [message] is asked for once the action is done, since only then is it known
/// what it did.
///
/// Everything it needs from [context] is taken before the action starts, so it
/// still works when the action removes the widget that was tapped, which a row
/// leaving its pile does every time.
Future<void> withUndo(
  BuildContext context, {
  required Iterable<ItemId> ids,
  required Future<void> Function() action,
  required String Function() message,
  Future<void> Function()? alsoUndo,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final recorder = container.read(undoRecorderProvider);

  final done = await recorder.track(ids, action, alsoUndo: alsoUndo);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message()),
      duration: undoWindow,
      persist: false,
      action: done.isEmpty
          ? null
          : SnackBarAction(
              label: 'Undo',
              onPressed: () => _undo(recorder, done, messenger),
            ),
    ),
  );
}

Future<void> _undo(
  UndoRecorder recorder,
  Undoable done,
  ScaffoldMessengerState messenger,
) async {
  var said = 'Undone.';
  try {
    await recorder.undo(done);
  } on Object {
    said = "That couldn't be undone.";
  }
  if (!messenger.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(said)));
}
