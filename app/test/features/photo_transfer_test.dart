/// Moving photographs, against a server that can be told to misbehave.
///
/// The rules about which copy wins are the core's and are tested there, and the
/// real server is in `sync_e2e_test.dart`. What is here is the engine between
/// them: what it sends twice, what it gives up on, and what it must never do
/// however badly things go.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/data/api/http_sync_remote.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/sync/photo_transfer.dart';

void main() {
  late _Server server;

  setUp(() => server = _Server());

  test('a photo and its cutout arrive on the other device', () async {
    final a = _Device(server);
    final b = _Device(server);
    await a.keep('tee-front', 'the photo');
    await a.keep('tee-front-cutout', 'the cutout');
    final tee = _item('tee', [_photo('tee-front', cutout: 'tee-front-cutout')]);
    await a.items.save(tee);
    await b.items.save(tee);

    final sent = await a.sync();
    expect((sent.sent, sent.received, sent.problem), (2, 0, null));
    final received = await b.sync();
    expect((received.sent, received.received), (0, 2));
    expect(received.summary, '2 photos received.');

    expect(await b.holding('tee-front'), 'the photo');
    expect(await b.holding('tee-front-cutout'), 'the cutout');
    expect(b.arrived, hasLength(2));
  });

  test('a repeat transfers nothing, and reads nothing', () async {
    final a = _Device(server);
    await a.keep('tee-front', 'photo');
    await a.items.save(_item('tee', [_photo('tee-front')]));
    await a.sync();
    server.calls.clear();
    a.images.reads = 0;

    final again = await a.sync();
    expect(again.moved, 0);
    expect(again.problem, isNull);
    expect(server.calls, ['list']);
    expect(a.images.reads, 0);
  });

  test('losing the index costs work, not transfers', () async {
    final a = _Device(server);
    await a.keep('tee-front', 'photo');
    await a.items.save(_item('tee', [_photo('tee-front')]));
    await a.sync();
    for (final lost in [null, 'not json', '{"tee-front":{"owners":[1]}}']) {
      a.index = lost;
      server.calls.clear();
      await a.sync();
      expect(server.calls, ['list'], reason: '$lost');
    }
  });

  test('with no photos, the server is not asked about any', () async {
    final a = _Device(server);
    await a.items.save(_item('tee', []));
    await a.sync();
    expect(server.calls, isEmpty);
  });

  test('a run cut short is finished by the next one', () async {
    final a = _Device(server);
    await a.wardrobeOf(10);
    var allowed = 4;
    server.onPut = (_) {
      if (allowed-- <= 0) throw const SyncFailure('Gone.');
    };

    final first = await a.sync();
    expect(first.wasCutOff, isTrue);
    expect(first.sent, 4);
    expect(first.problem, contains('only 4 of 10 photos. Gone.'));

    server
      ..onPut = null
      ..calls.clear();
    final second = await a.sync();
    expect(second.sent, 6);
    expect(server.held, hasLength(10));
    expect(server.calls.where((c) => c.startsWith('put')), hasLength(6));
  });

  test('no more than a few at once', () async {
    final a = _Device(server);
    await a.wardrobeOf(20);
    await a.sync();
    expect(server.held, hasLength(20));
    expect(server.mostAtOnce, 3);
  });

  group('one that will not go', () {
    test('refused, does not hold up the rest', () async {
      final a = _Device(server);
      await a.wardrobeOf(8);
      server.onPut = (name) {
        if (name == 'i0-front') {
          throw const SyncFailure('No.', isRetryable: false, statusCode: 415);
        }
      };

      final report = await a.sync();
      expect((report.sent, report.refused), (7, 1));
      expect(report.wasCutOff, isFalse);
      expect(report.problem, '1 photo refused by the server.');
    });

    test('several that break the server do not either', () async {
      // First in the queue on every run, so stopping for them would mean never
      // reaching the others.
      final a = _Device(server);
      await a.wardrobeOf(20);
      server.onPut = (name) {
        if (RegExp('i[0-4]-').hasMatch(name)) {
          throw const SyncFailure('Broken.', statusCode: 500);
        }
      };

      final report = await a.sync();
      expect((report.sent, report.unfinished), (15, 5));
      expect(report.wasCutOff, isFalse);
    });

    test('a dropped connection is tried once more', () async {
      final a = _Device(server);
      await a.wardrobeOf(3);
      var drops = 1;
      server.onPut = (_) {
        if (drops-- > 0) throw const SyncFailure('Dropped.');
      };
      final report = await a.sync();
      expect((report.sent, report.unfinished), (3, 0));
    });

    test('too large is not sent at all', () async {
      final a = _Device(server);
      await a.wardrobeOf(2);
      await a.keep('i0-front', 'x' * 100);
      server.maxBytes = 50;

      final report = await a.sync();
      expect((report.sent, report.tooLarge), (1, 1));
      expect(server.calls, isNot(contains('put i0-front')));
      expect(report.problem, contains('larger than the server takes'));
    });

    test('unreadable here is counted, not thrown', () async {
      final a = _Device(server);
      await a.wardrobeOf(3);
      a.images.unreadable = 'i1-front';
      final report = await a.sync();
      expect((report.sent, report.unsaved), (2, 1));
    });
  });

  group('limits', () {
    test('a full server still sends what this device lacks', () async {
      final a = _Device(server);
      await a.wardrobeOf(6);
      await a.items.save(_item('other', [_photo('other-front')]));
      server.put('other-front', 'from elsewhere');
      server.onPut = (_) =>
          throw const SyncFailure('Full.', isRetryable: false, statusCode: 507);

      final report = await a.sync();
      expect((report.received, report.noRoom), (1, 6));
      expect(report.wasCutOff, isFalse);
      expect(report.problem, 'The server has no room left: 6 photos not sent.');
      // Having been told, it does not carry every photo over to be told again.
      expect(
        server.calls.where((c) => c.startsWith('put')).length,
        lessThanOrEqualTo(3),
      );
    });

    test('a pause is given, and the run goes on', () async {
      final a = _Device(server);
      await a.wardrobeOf(6);
      var allowed = 2;
      server.onPut = (_) {
        if (allowed-- <= 0) {
          throw const SyncFailure(
            'Slow down.',
            statusCode: 429,
            retryAfter: Duration(seconds: 40),
          );
        }
      };
      a.onPause = () => allowed = 100;

      final report = await a.sync();
      expect(report.sent, 6);
      // One pause, though several requests were refused together.
      expect(a.pauses, [const Duration(seconds: 40)]);
      expect(a.progress.any((p) => p.waiting), isTrue);
    });

    test('a limit by the day is reported rather than waited out', () async {
      final a = _Device(server);
      await a.wardrobeOf(3);
      server.onPut = (_) => throw const SyncFailure(
        'Enough.',
        statusCode: 429,
        retryAfter: Duration(hours: 9),
      );
      final report = await a.sync();
      expect(a.pauses, isEmpty);
      expect(report.wasCutOff, isTrue);
      expect(report.stopped!.isRetryable, isTrue);
    });

    test('a server that only ever asks for pauses is given up on', () async {
      final a = _Device(server);
      await a.wardrobeOf(3);
      server.onPut = (_) => throw const SyncFailure('Wait.', statusCode: 429);
      final report = await a.sync();
      expect(a.pauses.length, lessThan(6));
      expect(report.wasCutOff, isTrue);
    });
  });

  test('a server from before photographs is said to be one', () async {
    final a = _Device(server);
    await a.wardrobeOf(1);
    server.isOld = true;
    final report = await a.sync();
    expect(report.unsupported, isTrue);
    expect(report.wasCutOff, isFalse);
    expect(report.problem, contains('too old to hold photos'));
  });

  test('one on neither side is explained', () async {
    final b = _Device(server);
    await b.items.save(_item('tee', [_photo('tee-front')]));
    final report = await b.sync();
    expect(report.elsewhere, 1);
    expect(report.problem, contains('Sync the device that has them'));
  });

  group('a cutout made again', () {
    test('under the same name reaches the other device', () async {
      final (a, b) = await _bothHaving(server);
      await b.keep('tee-front-cutout', 'better');
      await b.sync();
      await a.sync();
      expect(await a.holding('tee-front-cutout'), 'better');
    });

    test('while the older one is on its way down is not lost', () async {
      final (a, b) = await _bothHaving(server);
      await b.keep('tee-front-cutout', 'from the other device');
      await b.sync();

      server.onGet = (_) => a.keep('tee-front-cutout', 'just made here');
      final report = await a.sync();
      expect(await a.holding('tee-front-cutout'), 'just made here');
      expect(report.unfinished, 1);
    });
  });

  test('two originals under one name are both kept', () async {
    final a = _Device(server);
    await a.keep('tee-front', 'mine');
    await a.items.save(_item('tee', [_photo('tee-front')]));
    server.put('tee-front', 'theirs');
    final report = await a.sync();
    expect(report.moved, 0);
    expect(await a.holding('tee-front'), 'mine');
    expect(server.text('tee-front'), 'theirs');
  });

  test('bytes that are not the ones listed are not stored', () async {
    final a = _Device(server);
    await a.items.save(_item('tee', [_photo('tee-front')]));
    server.put('tee-front', 'real');
    server.damaged = true;
    final report = await a.sync();
    expect(report.unfinished, 1);
    expect(await a.holding('tee-front'), isNull);
  });

  group('letting go', () {
    test('a deleted garment takes its photos off both', () async {
      final (a, b) = await _bothHaving(server);
      final deleted = _item('tee', [], removed: true);

      await a.items.save(deleted);
      await a.sync();
      expect(server.held, isEmpty);

      await b.items.save(deleted);
      await b.sync();
      expect(await b.holding('tee-front'), isNull);
      expect(await b.holding('tee-front-cutout'), isNull);
    });

    test('a replaced cutout goes, and its photo stays', () async {
      final (a, _) = await _bothHaving(server);
      await a.keep('tee-front-cutout-edited', 'by hand');
      await a.items.save(
        _item('tee', [_photo('tee-front', cutout: 'tee-front-cutout-edited')]),
      );
      await a.sync();
      expect(server.held.keys, {'tee-front', 'tee-front-cutout-edited'});
    });

    test('a device that lost its wardrobe deletes nothing', () async {
      // A browser can clear the database and leave the settings. An empty
      // wardrobe is then not a person having thrown everything away.
      final (a, _) = await _bothHaving(server);
      final wiped = _Device(server)..index = a.index;
      await wiped.sync();
      expect(server.held, hasLength(2));
    });

    test('a photo missing from a garment still owned is kept', () async {
      final (a, _) = await _bothHaving(server);
      await a.items.save(_item('tee', []));
      await a.sync();
      expect(server.held, contains('tee-front'));
      expect(await a.holding('tee-front'), 'photo');
    });

    test('one never heard of is left alone', () async {
      final (a, _) = await _bothHaving(server);
      server.put('hat-front', 'just added elsewhere');
      await a.sync();
      expect(server.held, contains('hat-front'));
    });

    test('a file a listing shows stays here', () async {
      final (a, _) = await _bothHaving(server);
      a.used = {a.images.uriFor('tee-front')};
      await a.items.save(_item('tee', [], removed: true));
      await a.sync();
      expect(server.held, isEmpty);
      expect(await a.holding('tee-front'), 'photo');
      expect(await a.holding('tee-front-cutout'), isNull);
    });
  });

  test('a change of account stops it, and the index is not written', () async {
    final a = _Device(server);
    await a.wardrobeOf(10);
    server.onPut = (_) {
      if (server.held.length >= 2) a.cancelled = true;
    };
    await a.sync();
    expect(server.held.length, lessThan(10));
    final written = PhotoIndex.decode(a.index).entries.values;
    expect(written.every((entry) => entry.agreed == null), isTrue);
  });

  group('names', () {
    test('no path leaves the device, and one photo stays one', () async {
      final log = _Records();
      final items = InMemoryWardrobeRepository();
      final images = MemoryImageStore();
      final naming = PhotoNamingRemote(log, items: items, images: () => images);

      await naming.push(
        SyncPayload(
          items: [
            _item('tee', [
              _photo('file:///C:/Users/Somebody/images/tee-front.png'),
            ]),
          ],
        ),
      );
      expect(
        jsonEncode(log.pushed.single.items.single.toJson()),
        allOf(contains('wa-image:tee-front'), isNot(contains('Somebody'))),
      );

      // Already here from a sync before photographs could travel.
      final changed = DateTime.utc(2026, 8, 2);
      await items.save(
        _item('hat', [_photo('file:///phone/hat-front.png')], at: changed),
      );
      log.incoming = log.pushed.single;
      final pulled = await naming.pull();

      expect(
        pulled.items.single.photos.photos.single.uri,
        'wa-memory:tee-front',
      );
      final hat = (await items.byId(const ItemId('hat')))!;
      expect(hat.photos.photos.single.uri, 'wa-memory:hat-front');
      expect(hat.updatedAt, changed);
    });
  });
}

/// Two devices that have synced a garment with a photo and a cutout.
Future<(_Device, _Device)> _bothHaving(_Server server) async {
  final a = _Device(server);
  final b = _Device(server);
  final tee = _item('tee', [_photo('tee-front', cutout: 'tee-front-cutout')]);
  await a.keep('tee-front', 'photo');
  await a.keep('tee-front-cutout', 'cutout');
  for (final device in [a, b]) {
    await device.items.save(tee);
    await device.sync();
  }
  return (a, b);
}

class _Device {
  _Device(this.server);

  final _Server server;
  final items = InMemoryWardrobeRepository();
  final images = _Images();
  final arrived = <String>[];
  final progress = <PhotoProgress>[];
  final pauses = <Duration>[];
  void Function()? onPause;
  String? index;
  Set<String> used = const {};
  bool cancelled = false;

  Future<void> keep(String name, String text) =>
      images.save(utf8.encode(text), name: name);

  Future<String?> holding(String name) async {
    final bytes = await images.read(images.uriFor(name));
    return bytes == null ? null : utf8.decode(bytes);
  }

  Future<void> wardrobeOf(int count) async {
    for (var i = 0; i < count; i++) {
      await keep('i$i-front', 'photo $i');
      await items.save(_item('i$i', [_photo('i$i-front')]));
    }
  }

  Future<PhotoReport> sync() => PhotoTransfer(
    items: items,
    images: images,
    remote: server,
    readIndex: () => index,
    writeIndex: (text) async => index = text,
    alsoUsed: () async => used,
    onProgress: progress.add,
    onArrived: arrived.add,
    isCancelled: () => cancelled,
    pause: (wait) async {
      pauses.add(wait);
      onPause?.call();
    },
  ).run();
}

class _Images extends MemoryImageStore {
  int reads = 0;
  String? unreadable;

  @override
  Future<Uint8List?> read(String uri) async {
    reads++;
    if (unreadable case final name? when uri == uriFor(name)) {
      throw StateError('cannot read it');
    }
    return super.read(uri);
  }
}

class _Server implements PhotoRemote {
  final held = <String, Uint8List>{};
  final calls = <String>[];
  FutureOr<void> Function(String name)? onPut;
  FutureOr<void> Function(String name)? onGet;
  bool isOld = false;
  bool damaged = false;
  int? maxBytes;
  int _now = 0;
  int mostAtOnce = 0;

  void put(String name, String text) => held[name] = utf8.encode(text);

  String? text(String name) =>
      held[name] == null ? null : utf8.decode(held[name]!);

  Future<T> _busy<T>(Future<T> Function() work) async {
    _now++;
    if (_now > mostAtOnce) mostAtOnce = _now;
    try {
      await Future<void>.delayed(const Duration(milliseconds: 1));
      return await work();
    } finally {
      _now--;
    }
  }

  @override
  Future<RemotePhotos?> listPhotos() async {
    calls.add('list');
    if (isOld) return null;
    return RemotePhotos([
      for (final MapEntry(:key, :value) in held.entries)
        RemotePhoto(name: key, sha256: _sha(value)),
    ], maxBytes: maxBytes);
  }

  @override
  Future<void> putPhoto(
    String name,
    Uint8List bytes, {
    required String sha256,
    String? replacing,
  }) => _busy(() async {
    calls.add('put $name');
    await onPut?.call(name);
    expect(sha256, _sha(bytes));
    final current = held[name];
    if ((current == null ? null : _sha(current)) != replacing) {
      throw const SyncFailure('Changed.', isRetryable: false, statusCode: 412);
    }
    held[name] = bytes;
  });

  @override
  Future<Uint8List?> getPhoto(String name) => _busy(() async {
    calls.add('get $name');
    final bytes = held[name];
    await onGet?.call(name);
    return damaged ? utf8.encode('rubbish') : bytes;
  });

  @override
  Future<void> deletePhoto(String name, {required String sha256}) async {
    calls.add('delete $name');
    held.remove(name);
  }
}

class _Records implements SyncRemote {
  final pushed = <SyncPayload>[];
  SyncPayload incoming = const SyncPayload();

  @override
  Future<SyncPayload> pull({DateTime? since}) async => incoming;

  @override
  Future<DateTime> push(SyncPayload payload) async {
    pushed.add(payload);
    return DateTime.utc(2026, 8);
  }
}

String _sha(List<int> bytes) => crypto.sha256.convert(bytes).toString();

String _uri(String nameOrUri) =>
    nameOrUri.contains(':') ? nameOrUri : 'wa-memory:$nameOrUri';

ItemPhoto _photo(String name, {String? cutout}) => ItemPhoto(
  uri: _uri(name),
  cutoutUri: cutout == null ? null : _uri(cutout),
  role: PhotoRole.front,
  capturedAt: DateTime.utc(2026, 8),
);

WardrobeItem _item(
  String id,
  List<ItemPhoto> photos, {
  bool removed = false,
  DateTime? at,
}) => WardrobeItem(
  id: ItemId(id),
  name: id,
  type: Confident.fromUser(ItemType.tShirt),
  composition: Confident.fromUser(FabricComposition(const {Fiber.cotton: 100})),
  colors: Confident.fromUser(ColorPalette([ItemColor.fromHex('#F4F4F2')])),
  care: const CareProfile.unknown(),
  photos: PhotoSet(photos),
  lifecycle: removed ? LifecycleState.removed : LifecycleState.active,
  addedAt: DateTime.utc(2026),
  updatedAt: at ?? DateTime.utc(2026, 8),
);
