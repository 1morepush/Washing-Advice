/// A sync with no network: it counts, and does as it is told.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/features/sync/photo_transfer.dart';
import 'package:washing_advice/features/sync/sync_controller.dart';

class FakeSync extends SyncController {
  FakeSync(this._ref, {this.now = DateTime.now}) : super(_ref);

  final Ref _ref;
  final DateTime Function() now;

  int runs = 0;

  /// Set to fail with this instead of finishing.
  SyncFailed? fails;

  /// What it says about photographs.
  PhotoReport photos = const PhotoReport();

  /// How many times the server's copy was deleted.
  int deletions = 0;

  @override
  Future<String?> deleteFromServer() async {
    deletions++;
    await setToken(null);
    return null;
  }

  /// How long one takes.
  Duration takes = Duration.zero;

  /// What arrives from the other device.
  Future<void> Function()? onRun;

  @override
  Future<bool> run() async {
    if (state is SyncRunning) return false;
    runs++;
    final startedAt = now();
    state = const SyncRunning();
    if (takes > Duration.zero) await Future<void>.delayed(takes);
    if (fails case final failure?) {
      state = failure;
      return false;
    }
    await onRun?.call();
    // As the real one does: the mark, then everything on screen read again.
    await _ref
        .read(settingsStoreProvider)
        .setCursors(at: startedAt, localAt: startedAt);
    _ref.invalidate(ownedItemsProvider);
    state = SyncDone(
      SyncReport(pulled: 0, pushed: 1, merged: const {}, at: startedAt),
      photos: photos,
    );
    return true;
  }
}
