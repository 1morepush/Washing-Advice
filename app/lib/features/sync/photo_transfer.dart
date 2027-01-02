/// Moving photographs between this device and the sync server.
///
/// Records say which pictures a garment has; this makes sure the pictures are
/// there. It runs after the records have gone through and never stands in their
/// way: a wardrobe without one of its photographs is still a wardrobe.
///
/// What to do about each picture is the core's decision (`photoMove`). What is
/// here is doing it: a few at a time, from wherever the last run stopped, with
/// one that will not go left behind rather than holding up the rest.
///
/// ## Why it can stop anywhere
///
/// Nothing is remembered about a run in progress. Each one asks the server what
/// it holds, looks at what is here, and moves the difference, so a run that was
/// cut short is continued simply by starting another, and one with nothing to
/// move transfers nothing. What *is* kept, the [PhotoIndex], only saves work
/// and settles who changed a cutout last; losing it costs a slower next run.
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../data/api/http_sync_remote.dart';
import '../../data/images/image_store.dart';

// --- Names ------------------------------------------------------------------

/// [SyncRemote], with each picture named for whoever is reading.
///
/// A garment arrives with its pictures named as they are between devices, or as
/// an older version of the app on another device stored them, and is pointed at
/// this device's place for each before anything merges or saves it. Otherwise
/// the two names for one photograph would count as two photographs.
class PhotoNamingRemote implements SyncRemote {
  PhotoNamingRemote(
    this._remote, {
    required this._items,
    required this._images,
  });

  final SyncRemote _remote;
  final WardrobeRepository _items;

  /// Asked for only once the server has answered.
  final ImageStore Function() _images;

  @override
  Future<SyncPayload> pull({DateTime? since}) async {
    final incoming = await _remote.pull(since: since);
    final images = _images();
    if (images is! NamedImageStore) return incoming;
    final named = images as NamedImageStore;

    String toHere(String uri) => switch (photoNameIn(uri)) {
      final String name => named.uriFor(name),
      null => uri,
    };

    // Garments already here can hold another device's names too, from a sync
    // before photographs could travel. Saved without touching `updatedAt`:
    // nobody edited anything, and there is nothing to tell the other devices.
    for (final item in await _items.query(
      const WardrobeQuery(includeRemoved: true),
    )) {
      if (identical(item.withPhotoUris(toHere), item)) continue;
      // Read again, in case it was edited while the list was being gone over.
      final latest = await _items.byId(item.id);
      if (latest != null) await _items.save(latest.withPhotoUris(toHere));
    }

    return SyncPayload(
      items: [for (final item in incoming.items) item.withPhotoUris(toHere)],
      events: incoming.events,
      serverTime: incoming.serverTime,
    );
  }

  @override
  Future<DateTime> push(SyncPayload payload) => _remote.push(
    SyncPayload(
      items: [
        for (final item in payload.items)
          item.withPhotoUris(
            (uri) => switch (photoNameIn(uri)) {
              final String name => sharedPhotoUri(name),
              null => uri,
            },
          ),
      ],
      events: payload.events,
      serverTime: payload.serverTime,
    ),
  );
}

// --- What is remembered -----------------------------------------------------

/// What is known about one picture.
class PhotoEntry {
  PhotoEntry({
    this.stamp,
    this.sha256,
    this.agreed,
    this.isCutout = false,
    this.owners = const {},
  });

  /// The store's stamp when [sha256] was worked out.
  String? stamp;
  String? sha256;

  /// The digest both sides had when they last matched.
  String? agreed;

  bool isCutout;

  /// The garments that showed it, when last looked.
  Set<String> owners;
}

/// What sync knows about each picture, by name.
class PhotoIndex {
  PhotoIndex([Map<String, PhotoEntry>? entries]) : entries = entries ?? {};

  /// Reads what [encode] wrote. Anything unreadable is an empty index, which
  /// costs one slower run and nothing else.
  factory PhotoIndex.decode(String? text) {
    if (text == null) return PhotoIndex();
    try {
      final json = jsonDecode(text) as Map<String, Object?>;
      return PhotoIndex({
        for (final MapEntry(:key, :value) in json.entries)
          if (value case final Map<String, Object?> entry)
            key: PhotoEntry(
              stamp: entry['stamp'] as String?,
              sha256: entry['sha256'] as String?,
              agreed: entry['agreed'] as String?,
              isCutout: entry['cutout'] == true,
              owners: {
                for (final id in entry['owners'] as List<Object?>? ?? const [])
                  id! as String,
              },
            ),
      });
    } on Object {
      return PhotoIndex();
    }
  }

  final Map<String, PhotoEntry> entries;

  String encode() => jsonEncode({
    for (final MapEntry(:key, :value) in entries.entries)
      key: {
        if (value.stamp != null) 'stamp': value.stamp,
        if (value.sha256 != null) 'sha256': value.sha256,
        if (value.agreed != null) 'agreed': value.agreed,
        if (value.isCutout) 'cutout': true,
        'owners': value.owners.toList(),
      },
  });
}

// --- What is reported -------------------------------------------------------

/// How far a run has got.
class PhotoProgress {
  const PhotoProgress({this.done = 0, this.total = 0, this.waiting = false});

  final int done;

  /// How many are to be moved, or 0 while that is being worked out.
  final int total;

  /// The server asked for a pause, and it is being given one.
  final bool waiting;

  /// The same, for a person.
  String get label {
    if (total == 0) return 'Garments synced. Checking photos…';
    final count = 'Syncing photos, $done of $total';
    return waiting ? '$count. The server asked for a short pause.' : '$count…';
  }
}

/// What a run did, and what it could not.
class PhotoReport {
  const PhotoReport({
    this.sent = 0,
    this.received = 0,
    this.noRoom = 0,
    this.tooLarge = 0,
    this.refused = 0,
    this.unfinished = 0,
    this.unsaved = 0,
    this.elsewhere = 0,
    this.total = 0,
    this.unsupported = false,
    this.stopped,
  });

  final int sent;
  final int received;

  /// Not sent, because the server is full.
  final int noRoom;

  /// Not sent, because each is over the server's limit for one picture.
  final int tooLarge;

  /// The server would not take these.
  final int refused;

  /// Went wrong in a way the next run may well not.
  final int unfinished;

  /// Arrived, but this device could not store them, or could not read its own.
  final int unsaved;

  /// On neither side. Whichever device has them has not sent them.
  final int elsewhere;

  /// How many there were to move.
  final int total;

  /// The server is from before photographs could be synced.
  final bool unsupported;

  /// What ended the run before everything had been tried.
  final SyncFailure? stopped;

  int get moved => sent + received;

  /// Whether the run was cut short by something that would stop the next sync
  /// of anything, or that will pass. A full server is neither: garments still
  /// sync, and trying again sooner does not help.
  bool get wasCutOff => switch (stopped) {
    null => false,
    SyncFailure(isRetryable: true) => true,
    SyncFailure(:final statusCode) => statusCode == 401 || statusCode == 410,
  };

  /// What moved, for a person, or null when nothing did.
  String? get summary {
    final parts = [
      if (received > 0) '${_photos(received)} received',
      if (sent > 0) '${_photos(sent)} sent',
    ];
    return parts.isEmpty ? null : '${parts.join(', ')}.';
  }

  /// What is missing and what would help, or null when nothing is.
  String? get problem {
    final parts = [
      if (stopped case final failure?)
        total == 0
            ? 'Your garments are synced, but not their photos. $failure'
            : 'Your garments are synced, but only $moved of '
                  '${_photos(total)}. $failure',
      if (unsupported)
        'This server is too old to hold photos, so only the garments were '
            'synced.',
      if (noRoom > 0)
        'The server has no room left: ${_photos(noRoom)} not sent.',
      if (tooLarge > 0)
        '${_photos(tooLarge)} not sent: larger than the server takes.',
      if (refused > 0) '${_photos(refused)} refused by the server.',
      if (unsaved > 0)
        '${_photos(unsaved)} could not be read or saved on this device. It may '
            'be out of space.',
      // Said of a run that got to the end. One that stopped has said so.
      if (unfinished > 0 && stopped == null)
        '${_photos(unfinished)} did not go through. The next sync tries again.',
      if (elsewhere > 0)
        '${_photos(elsewhere)} not on the server yet. Sync the device that '
            'has them.',
    ];
    return parts.isEmpty ? null : parts.join(' ');
  }
}

String _photos(int count) => count == 1 ? '1 photo' : '$count photos';

// --- The transfer -----------------------------------------------------------

class PhotoTransfer {
  PhotoTransfer({
    required this.items,
    required this.images,
    required this.remote,
    required this.readIndex,
    required this.writeIndex,
    this.alsoUsed,
    this.onProgress,
    this.onArrived,
    this.isCancelled,
    this.concurrency = 3,
    this.pause = Future<void>.delayed,
  });

  final WardrobeRepository items;
  final ImageStore images;
  final PhotoRemote remote;

  final String? Function() readIndex;
  final Future<void> Function(String text) writeIndex;

  /// URIs something other than a garment shows, whose files must stay here.
  final Future<Set<String>> Function()? alsoUsed;

  final void Function(PhotoProgress progress)? onProgress;

  /// Called with the URI of each picture as it is stored here.
  final void Function(String uri)? onArrived;

  /// Asked between pictures. The account may be changed while this runs.
  final bool Function()? isCancelled;

  /// How many requests at once. Few: the server holds each upload in memory
  /// whole, and a phone each download.
  final int concurrency;

  /// Waits, so that a test need not.
  final Future<void> Function(Duration wait) pause;

  /// The longest pause a server is given. Its limit by the minute asks for less
  /// than this, and its limit by the day for a great deal more, which is not
  /// something to sit through.
  static const longestPause = Duration(seconds: 90);

  /// Failures in a row that say the connection has gone, or the storage is
  /// full, rather than that one picture is unlucky.
  static const _failuresThatStop = 4;

  /// The same when the server is there and answers with an error. That can be
  /// about the picture, and a few bad ones must not keep the rest from being
  /// reached, run after run.
  static const _errorsThatStop = 12;

  /// Pictures moved between one saving of the index and the next.
  static const _saveEvery = 25;

  late final NamedImageStore _named;
  late final PhotoIndex _index;

  final _queue = Queue<_Job>();
  SyncFailure? _stopped;
  Future<void>? _pausing;
  int _pausesInARow = 0;
  int _failuresInARow = 0;
  int _unsavedInARow = 0;
  bool _serverFull = false;

  int _total = 0;
  int _settled = 0;
  int _sent = 0;
  int _received = 0;
  int _noRoom = 0;
  int _tooLarge = 0;
  int _refused = 0;
  int _unfinished = 0;
  int _unsaved = 0;
  int _elsewhere = 0;

  bool get _cancelled => isCancelled?.call() ?? false;

  /// Moves whatever needs moving. Once per object.
  ///
  /// Reports failures rather than throwing them, the server's and the
  /// storage's both.
  Future<PhotoReport> run() async {
    if (images is! NamedImageStore) return const PhotoReport();
    _named = images as NamedImageStore;
    _index = PhotoIndex.decode(readIndex());

    final wardrobe = await items.query(
      const WardrobeQuery(includeRemoved: true),
    );
    final shown = SharedPhoto.shownBy(wardrobe);
    if (shown.isEmpty && _index.entries.isEmpty) return const PhotoReport();

    _tell();
    final RemotePhotos? listed;
    try {
      listed = await _listed();
    } on SyncFailure catch (failure) {
      return PhotoReport(stopped: failure);
    }
    if (listed == null) return PhotoReport(unsupported: shown.isNotEmpty);

    final remote = {for (final p in listed.photos) p.name: p.sha256};
    await _plan(shown, remote, listed.maxBytes);
    await _forget(wardrobe, shown, remote);
    await _save();

    _total = _queue.length;
    if (_total > 0) _tell();
    await Future.wait([for (var i = 0; i < concurrency; i++) _work()]);
    await _save();

    return PhotoReport(
      sent: _sent,
      received: _received,
      noRoom: _noRoom,
      tooLarge: _tooLarge,
      refused: _refused,
      unfinished: _unfinished,
      unsaved: _unsaved,
      elsewhere: _elsewhere,
      total: _total,
      stopped: _stopped,
    );
  }

  Future<RemotePhotos?> _listed() async {
    while (true) {
      try {
        return await remote.listPhotos();
      } on SyncFailure catch (failure) {
        if (!_mayWaitFor(failure)) rethrow;
        await _wait(failure);
      }
    }
  }

  /// Compares every picture shown with what the server holds.
  Future<void> _plan(
    List<SharedPhoto> shown,
    Map<String, String> remote,
    int? maxBytes,
  ) async {
    final uploads = <_Job>[];
    for (final photo in shown) {
      if (_cancelled) return;
      final entry = _index.entries[photo.name] ??= PhotoEntry();
      entry
        ..isCutout = photo.isCutout
        ..owners = {for (final id in photo.owners) id.value};

      final String? local;
      try {
        local = await _digest(photo.name, entry);
      } on Object {
        _unsaved++;
        continue;
      }

      final there = remote[photo.name];
      final job = _Job(
        photo,
        entry,
        remote: there,
        stamp: local == null ? null : entry.stamp,
        maxBytes: maxBytes,
      );
      switch (photoMove(
        photo,
        local: local,
        remote: there,
        agreed: entry.agreed,
      )) {
        case PhotoMove.nothing:
          entry.agreed = local;
        case PhotoMove.upload:
          uploads.add(job..isUpload = true);
        case PhotoMove.download:
          _queue.add(job);
        case PhotoMove.wait:
          _elsewhere++;
        case PhotoMove.keepBoth:
          // Two originals under one name, which the app never makes. Each
          // device keeps what it has, and there is nothing for a person to do.
          break;
      }
    }
    // What is missing here first: it is what somebody is looking at.
    _queue.addAll(uploads);
  }

  /// The digest of what is stored here under [name], or null for nothing.
  Future<String?> _digest(String name, PhotoEntry entry) async {
    final uri = _named.uriFor(name);
    // Before the bytes, so that a change in between is seen next time.
    final stamp = await _named.stampOf(uri);
    if (stamp == null) return null;
    if (stamp == entry.stamp && entry.sha256 != null) return entry.sha256;

    final bytes = await images.read(uri);
    // No bytes is not a picture, and neither is no file.
    if (bytes == null || bytes.isEmpty) return null;
    entry
      ..stamp = stamp
      ..sha256 = _sha256(bytes);
    // Hashing is the one thing here that does not wait for anything, and a
    // wardrobe's worth of it in one go would freeze the screen.
    await Future<void>.delayed(Duration.zero);
    return entry.sha256;
  }

  /// Lets go of pictures nothing shows any more, here and on the server.
  ///
  /// Only ones this device itself saw on a garment, and only while it still has
  /// a record of that garment: deleted, or showing a different cutout. A
  /// picture it has never heard of belongs to a garment another device has just
  /// added. And a device that lost its wardrobe — a browser that cleared its
  /// storage — must not conclude that nobody wants the photographs.
  Future<void> _forget(
    List<WardrobeItem> wardrobe,
    List<SharedPhoto> shown,
    Map<String, String> remote,
  ) async {
    final wanted = {for (final photo in shown) photo.name};
    final state = {for (final item in wardrobe) item.id.value: item.lifecycle};
    final gone = [
      for (final MapEntry(:key, :value) in _index.entries.entries)
        if (!wanted.contains(key) &&
            value.owners.isNotEmpty &&
            value.owners.every(
              (id) => value.isCutout
                  ? state.containsKey(id)
                  : state[id] == LifecycleState.removed,
            ))
          key,
    ];
    if (gone.isEmpty) return;

    final Set<String> used;
    try {
      used = await alsoUsed?.call() ?? const {};
    } on Object {
      return; // Not knowing what is used is a reason to keep everything.
    }

    for (final name in gone) {
      if (_cancelled) return;
      final uri = _named.uriFor(name);
      try {
        if (remote[name] case final String sha256) {
          await this.remote.deletePhoto(name, sha256: sha256);
        }
        if (!used.contains(uri)) await images.delete(uri);
      } on SyncFailure catch (failure) {
        // Space, not a garment. Still in the index, so the next run tries
        // again, and this one need not wait for a server that has gone.
        if (failure.isRetryable) return;
        continue;
      } on Object {
        continue;
      }
      _index.entries.remove(name);
    }
  }

  Future<void> _work() async {
    while (_stopped == null && !_cancelled && _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      if (!await _attempt(job)) continue;
      _settled++;
      _tell();
      if (_settled % _saveEvery == 0) await _save();
    }
  }

  /// Tries [job]. False when it went back in the queue, or the run is over.
  Future<bool> _attempt(_Job job) async {
    while (true) {
      await _pausing;
      if (_stopped != null || _cancelled) return false;
      try {
        final moved = await (job.isUpload ? _upload(job) : _download(job));
        if (moved) _pausesInARow = _failuresInARow = 0;
        return true;
      } on SyncFailure catch (failure) {
        final code = failure.statusCode;
        if (_mayWaitFor(failure)) {
          await _wait(failure);
          continue;
        }
        if (code == 507) {
          // Downloads can go on, and so can an upload that replaces something.
          _serverFull = true;
          _noRoom++;
          return true;
        }
        if (code == 401 || code == 410 || code == 429) {
          _stopped = failure;
          return false;
        }
        if (code == null || code == 408 || code >= 500) {
          final isOutage = code == null || (code >= 502 && code <= 504);
          _failuresInARow++;
          if (_failuresInARow >=
              (isOutage ? _failuresThatStop : _errorsThatStop)) {
            _stopped = failure;
            return false;
          }
          if (job.hasFailed) {
            _unfinished++;
            return true;
          }
          // Once more, after the others have had their turn.
          job.hasFailed = true;
          _queue.add(job);
          return false;
        }
        // 412: another device sent its own in the meantime. The next run
        // compares against that one.
        code == 412 ? _unfinished++ : _refused++;
        return true;
      } on Object {
        // This device's own storage.
        _unsaved++;
        _unsavedInARow++;
        return true;
      }
    }
  }

  /// Sends one. True when a request was answered.
  Future<bool> _upload(_Job job) async {
    final name = job.photo.name;
    if (_serverFull) {
      _noRoom++;
      return false;
    }
    final uri = _named.uriFor(name);
    final stamp = await _named.stampOf(uri);
    final bytes = await images.read(uri);
    // Deleted since the run began. There is nothing to send.
    if (stamp == null || bytes == null || bytes.isEmpty) return false;
    if (job.maxBytes case final int most when bytes.length > most) {
      _tooLarge++;
      return false;
    }

    final sha256 = stamp == job.stamp ? job.entry.sha256! : _sha256(bytes);
    await remote.putPhoto(name, bytes, sha256: sha256, replacing: job.remote);
    job.entry
      ..stamp = stamp
      ..sha256 = sha256
      ..agreed = sha256;
    _sent++;
    return true;
  }

  /// Fetches one. True when a request was answered.
  Future<bool> _download(_Job job) async {
    // A full device fails the same way for every picture, after fetching it.
    if (_unsavedInARow >= _failuresThatStop) {
      _unsaved++;
      return false;
    }
    final name = job.photo.name;
    final bytes = await remote.getPhoto(name);
    if (bytes == null) {
      _elsewhere++;
      return true;
    }
    if (_sha256(bytes) != job.remote) {
      // Replaced since it was listed, or damaged on the way.
      _unfinished++;
      return true;
    }

    // The mask editor may have been saved while this was on its way, and the
    // account may have been changed.
    final uri = _named.uriFor(name);
    if (_cancelled) return true;
    final asCompared = job.stamp == null
        ? (await images.read(uri))?.isEmpty ?? true
        : await _named.stampOf(uri) == job.stamp;
    if (!asCompared) {
      _unfinished++;
      return true;
    }

    await images.save(bytes, name: name);
    _unsavedInARow = 0;
    job.entry
      ..stamp = await _named.stampOf(uri)
      ..sha256 = job.remote
      ..agreed = job.remote;
    _received++;
    onArrived?.call(uri);
    return true;
  }

  // --- Pausing ---

  bool _mayWaitFor(SyncFailure failure) =>
      failure.statusCode == 429 &&
      _pausesInARow < _failuresThatStop &&
      (failure.retryAfter ?? Duration.zero) <= longestPause;

  /// Waits as long as the server asked, everybody together.
  Future<void> _wait(SyncFailure failure) async {
    // Requests already on their way when the first was refused are refused too,
    // and are one pause, not several.
    await (_pausing ??= () async {
      _pausesInARow++;
      _tell(waiting: true);
      // A server that did not say how long still asked for something.
      final asked = failure.retryAfter?.inSeconds ?? 5;
      await pause(Duration(seconds: math.max(1, asked)));
      _pausing = null;
      _tell();
    }());
  }

  void _tell({bool waiting = false}) {
    if (_cancelled) return;
    onProgress?.call(
      PhotoProgress(done: _settled, total: _total, waiting: waiting),
    );
  }

  Future<void> _save() async {
    // The index belongs to the account this run began with.
    if (_cancelled) return;
    try {
      await writeIndex(_index.encode());
    } on Object {
      // It only saves work. A browser with no room for it still syncs.
    }
  }
}

/// One picture to move.
class _Job {
  _Job(
    this.photo,
    this.entry, {
    required this.remote,
    required this.stamp,
    required this.maxBytes,
  });

  final SharedPhoto photo;
  final PhotoEntry entry;

  /// The digest of the server's, when it was listed.
  final String? remote;

  /// The stamp of this device's, when it was compared.
  final String? stamp;

  final int? maxBytes;

  bool isUpload = false;
  bool hasFailed = false;
}

String _sha256(Uint8List bytes) => crypto.sha256.convert(bytes).toString();
