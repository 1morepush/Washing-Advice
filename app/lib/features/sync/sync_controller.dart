/// Running a sync, and saying what happened.
///
/// The reconciliation itself is entirely the core's — this holds the wiring
/// and the screen-facing state. Sync is never blocking and never mandatory:
/// the app works offline by design, so a failure here is information, not an
/// error state to trap someone in.
library;

import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../data/api/http_sync_remote.dart';
import '../../widgets/stored_image.dart';
import 'photo_transfer.dart';

/// Where a sync has got to.
sealed class SyncState {
  const SyncState();
}

/// Sync is not configured. Not a failure — most installs never turn it on.
final class SyncOff extends SyncState {
  const SyncOff();
}

final class SyncIdle extends SyncState {
  const SyncIdle({this.lastSyncedAt});

  final DateTime? lastSyncedAt;
}

final class SyncRunning extends SyncState {
  const SyncRunning({this.photos});

  /// How far the photographs have got, once the records are through.
  final PhotoProgress? photos;
}

final class SyncDone extends SyncState {
  const SyncDone(this.report, {this.photos = const PhotoReport()});

  /// What happened to the records, which all went through.
  final SyncReport report;

  /// What happened to the photographs, some of which may not have.
  final PhotoReport photos;
}

final class SyncFailed extends SyncState {
  const SyncFailed(
    this.message, {
    required this.isRetryable,
    this.garmentsSynced = false,
  });

  final String message;
  final bool isRetryable;

  /// Only the photographs were cut off; every garment went through.
  final bool garmentsSynced;
}

/// Persists the cursors in the same store as every other setting.
class SettingsSyncCursor implements SyncCursor {
  const SettingsSyncCursor(this._settings);

  final SettingsStore _settings;

  @override
  Future<DateTime?> lastSyncedAt() async => _settings.syncedAt;

  @override
  Future<DateTime?> lastPushedAt() async => _settings.pushedAt;

  @override
  Future<void> record(DateTime at, {DateTime? localAt}) =>
      _settings.setCursors(at: at, localAt: localAt);
}

/// A cursor that stops moving once the account it belongs to is changed.
///
/// A token can be replaced while a sync is out. What that sync then recorded
/// would be about the old account, and the new one would be asked only for what
/// changed after it.
class _CursorWhile extends SettingsSyncCursor {
  const _CursorWhile(super.settings, this._isCurrent);

  final bool Function() _isCurrent;

  @override
  Future<void> record(DateTime at, {DateTime? localAt}) async {
    if (_isCurrent()) await super.record(at, localAt: localAt);
  }
}

class SyncController extends StateNotifier<SyncState> {
  SyncController(this._ref) : super(const SyncOff()) {
    final settings = _ref.read(settingsStoreProvider);
    state = _ref.read(syncTokenProvider) == null
        ? const SyncOff()
        : SyncIdle(lastSyncedAt: settings.syncedAt);
  }

  final Ref _ref;

  /// Counts changes of token, so that a run can tell it has been overtaken.
  int _account = 0;

  /// Runs one sync, if it is configured.
  ///
  /// Returns whether it succeeded, for callers that chain — but the state is
  /// the real output, because every screen showing sync wants the reason too.
  Future<bool> run() async {
    // One at a time. A sync started while another is in flight — the app
    // resuming while "Sync now" is mid-tap — would push the same changes
    // twice and race the first run to the cursor. The running one is the
    // answer to both callers.
    if (state is SyncRunning) return false;

    final token = _ref.read(syncTokenProvider);
    if (token == null) {
      state = const SyncOff();
      return false;
    }

    final baseUrl = _ref.read(syncBaseUrlProvider);
    if (!tokenMayTravelTo(baseUrl)) {
      // Refused here rather than trusted to the server: by the time a server
      // could object, the token has already crossed the network in the clear.
      state = const SyncFailed(
        'The server address starts with http://, which would send your sync '
        'token unencrypted. Use an https:// address — plain http only works '
        'for this device or your own home network.',
        isRetryable: false,
      );
      return false;
    }

    state = const SyncRunning();

    final account = _account;
    bool isCurrent() => mounted && account == _account;
    void show(SyncState next) {
      if (isCurrent()) state = next;
    }

    final settings = _ref.read(settingsStoreProvider);
    final repository = _ref.read(wardrobeRepositoryProvider);
    final remote = HttpSyncRemote(baseUrl: baseUrl, token: token);

    try {
      await _startAfreshOn('$baseUrl', settings);

      final report = await SyncEngine(
        items: repository,
        events: _ref.read(eventLogProvider),
        remote: PhotoNamingRemote(
          remote,
          items: repository,
          images: () => _ref.read(imageStoreProvider),
        ),
        cursor: _CursorWhile(settings, isCurrent),
      ).sync();
      if (!mounted) return false;

      if (!report.succeeded) {
        // Taken from the report rather than assumed: a server that does not
        // offer sync at all, or a rejected token, must not be handed a "Try
        // again" that will fail identically every time.
        show(
          SyncFailed(
            report.failure ?? 'Sync did not complete.',
            isRetryable: report.isRetryable,
          ),
        );
        return false;
      }

      // A garment deleted on another device has just become a tombstone
      // here. Queries hide it, but a saved outfit still names it — the same
      // cleanup deleting locally does, applied to the deletions that arrived.
      for (final id in report.merged.keys) {
        final item = await repository.byId(id);
        if (item?.lifecycle == LifecycleState.removed) {
          await _ref.read(outfitRepositoryProvider).removeItem(id);
        }
      }

      // Everything downstream of storage is now potentially stale: items were
      // merged, events appended, counters rebuilt. Invalidated in one place
      // rather than left to each screen to notice — including every open
      // detail screen, which otherwise showed the pre-sync garment until it
      // was closed and reopened.
      _ref
        ..invalidate(ownedItemsProvider)
        ..invalidate(ownedCountProvider)
        ..invalidate(itemProvider)
        ..invalidate(wearsProvider)
        ..invalidate(savedOutfitsProvider);

      if (!isCurrent()) return false;

      // Only now, with the garments on screen: photographs take as long as
      // they take, and nothing above waits for them.
      final photos = await _photos(remote, repository, settings, isCurrent);
      if (!isCurrent()) return false;

      if (photos.wasCutOff) {
        // A failure although the garments are through, because it is one that
        // is worth another go and this is the state that says so.
        show(
          SyncFailed(
            photos.problem!,
            isRetryable: photos.stopped!.isRetryable,
            garmentsSynced: true,
          ),
        );
        return false;
      }

      show(SyncDone(report, photos: photos));
      return true;
    } on SyncFailure catch (failure) {
      show(SyncFailed(failure.message, isRetryable: failure.isRetryable));
      return false;
    } on Exception catch (error) {
      // Not only the transport can fail. A sync reads and rewrites local
      // storage throughout — merging items, appending events, replaying
      // counters — and a browser origin that has run out of quota throws
      // there rather than over the wire. Uncaught, the state stayed
      // `SyncRunning`, which is what disables the "Sync now" button: the
      // section would have sat on "Syncing…" with nothing left to press.
      //
      // Not marked retryable. That wording promises the app will try again
      // by itself, and for a failure nothing here recognises that is a
      // guess; the button comes back either way.
      show(SyncFailed('Sync could not finish. $error', isRetryable: false));
      return false;
    } finally {
      remote.close();
    }
  }

  /// Forgets where the last sync got to when it was with another server.
  ///
  /// Somebody who moves from a hosted server to one at home, or back, keeps the
  /// token. With the old cursors the new server would be sent only what changed
  /// since, and hold a wardrobe with most of it missing.
  Future<void> _startAfreshOn(String server, SettingsStore settings) async {
    final before = settings.syncServer;
    if (before == server) return;
    // Unknown is an app that synced before this was kept. Its server has
    // almost certainly not changed in the same moment.
    if (before != null) {
      await settings.clearCursors();
      await settings.setPhotoIndex(null);
    }
    await settings.setSyncServer(server);
  }

  Future<PhotoReport> _photos(
    PhotoRemote remote,
    WardrobeRepository repository,
    SettingsStore settings,
    bool Function() isCurrent,
  ) async {
    final arrived = <String>[];
    try {
      return await PhotoTransfer(
        items: repository,
        images: _ref.read(imageStoreProvider),
        remote: remote,
        readIndex: () => settings.photoIndex,
        writeIndex: settings.setPhotoIndex,
        // A listing made by an early version points at the garment's own file.
        alsoUsed: () async => {
          for (final listing
              in await _ref.read(listingRepositoryProvider).all())
            for (final photo in listing.photos) photo.uri,
        },
        onProgress: (progress) {
          if (isCurrent()) state = SyncRunning(photos: progress);
        },
        onArrived: arrived.add,
        isCancelled: () => !isCurrent(),
      ).run();
    } finally {
      // Whatever was drawn without its picture, or with an older cutout under
      // the same name, is drawn again.
      if (arrived.isNotEmpty && mounted) {
        for (final uri in arrived) {
          _ref.invalidate(imageBytesProvider(uri));
        }
        forgetDecodedImages();
        _ref.read(arrivedImagesProvider.notifier).state++;
      }
    }
  }

  /// Stores a new token and forgets the cursors.
  ///
  /// Cursors belong to an account. Carrying one across a change of credential
  /// would make a brand-new account look as though it had already been synced,
  /// and the first pull would ask for "everything since yesterday" from a
  /// server that has nothing.
  Future<void> setToken(String? token) async {
    final settings = _ref.read(settingsStoreProvider);
    // First, so that a sync already out stops recording where it got to.
    _account++;
    await settings.setSyncToken(token);
    await settings.clearCursors();
    await settings.setPhotoIndex(null);
    _ref.read(syncTokenProvider.notifier).state = settings.syncToken;

    state = settings.syncToken == null ? const SyncOff() : const SyncIdle();
  }

  /// Deletes everything this wardrobe has on the server, and unlinks.
  ///
  /// Returns why it could not, or null when it is gone. Nothing on any device is
  /// touched. The token is finished afterwards, here and on every other device
  /// that has it, so keeping it would only make each later sync fail.
  Future<String?> deleteFromServer() async {
    // A run in hand would go on sending what this is deleting.
    if (state is SyncRunning) {
      return 'A sync is running. Try again when it has finished.';
    }
    final token = _ref.read(syncTokenProvider);
    if (token == null) return null;
    final baseUrl = _ref.read(syncBaseUrlProvider);
    if (!tokenMayTravelTo(baseUrl)) {
      return 'The server address starts with http://, which would send your '
          'sync token unencrypted.';
    }

    // Running, so that no sync can start until this is over.
    state = const SyncRunning();
    final remote = HttpSyncRemote(baseUrl: baseUrl, token: token);
    String? problem;
    try {
      await remote.deleteEverything();
    } on SyncFailure catch (failure) {
      problem = switch (failure.statusCode) {
        // Deleted already: from another device, or by an attempt whose answer
        // never arrived.
        410 => null,
        405 => 'This server is too old to delete a wardrobe when asked.',
        _ => failure.message,
      };
    } finally {
      remote.close();
    }
    if (!mounted) return problem;
    if (problem != null) {
      state = SyncIdle(lastSyncedAt: _ref.read(settingsStoreProvider).syncedAt);
      return problem;
    }
    await setToken(null);
    return null;
  }

  /// A fresh credential, long enough to be worth having.
  ///
  /// Generated on the device rather than issued by the server, which is what
  /// makes the server's account model a pure function of the token: there is
  /// no registration step to fail, and no list of users to leak.
  static String generateToken([math.Random? random]) {
    final source = random ?? _secureOrFallback();
    const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
    // 48 characters over a 36-symbol alphabet is about 248 bits, comfortably
    // past the server's 32-character floor and past brute force.
    return List.generate(
      48,
      (_) => alphabet[source.nextInt(alphabet.length)],
    ).join();
  }

  static math.Random _secureOrFallback() {
    try {
      return math.Random.secure();
    } on UnsupportedError {
      // Unlike an item id, this one *is* a secret, so a predictable fallback
      // would be a real weakness rather than a cosmetic one. Refusing is the
      // honest response: the user can paste a token generated elsewhere.
      throw StateError(
        'This device has no secure random source, so it cannot generate a '
        'sync token. Generate one elsewhere and paste it in.',
      );
    }
  }
}

/// Where sync talks to. The same server as scanning, unless one is set.
final syncBaseUrlProvider = Provider<Uri>((ref) {
  final raw = ref.watch(backendUrlProvider).trim();
  final parsed = Uri.parse(raw);
  return parsed.path.endsWith('/')
      ? parsed
      : parsed.replace(path: '${parsed.path}/');
});

final syncControllerProvider = StateNotifierProvider<SyncController, SyncState>(
  SyncController.new,
);
