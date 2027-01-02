/// Two devices, one real server.
///
/// Every other sync test uses a fake on one side or the other. This one starts
/// the actual FastAPI service and drives two independent `SyncEngine`s against
/// it, because the failure this is really guarding against is a *wire* failure
/// — a field name that differs between Dart's `toJson` and Python's camelCase
/// aliasing, a timestamp format one side cannot parse, a cursor that skips a
/// record. Unit tests on both sides pass happily while that is broken.
///
/// Skipped when `uv` is not on the PATH, so a Flutter-only checkout still has
/// a green suite. CI runs it in a job that has both toolchains, which is the
/// only place the skip would hide something.
@Tags(['e2e'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:image/image.dart' as img;
import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/data/api/http_sync_remote.dart';
import 'package:washing_advice/data/images/file_image_store.dart';
import 'package:washing_advice/data/images/image_store.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/sync/photo_transfer.dart';

void main() {
  // Guarded rather than assumed. A Flutter-only checkout has no `uv`, and a
  // suite that fails there would train people to ignore a red bar. CI runs
  // these in a job that has both toolchains, which is the only place where
  // skipping would hide a real failure.
  final missingUv = _uvIsUnavailable();

  group('sync, end to end', skip: missingUv, () {
    _tests();
  });
}

String? _uvIsUnavailable() {
  try {
    final found = Process.runSync('uv', ['--version']);
    if (found.exitCode == 0) return null;
  } on Exception {
    // Falls through to the skip reason below.
  }
  return 'needs `uv` on the PATH to start the server';
}

void _tests() {
  late Process server;
  late Uri baseUrl;
  final output = <String>[];
  int? diedWith;

  setUpAll(() async {
    final serverDirectory = _findServerDirectory();

    // Port 0 lets the OS choose, but uvicorn does not report the chosen port
    // in a machine-readable way, so a port is picked here by binding and
    // immediately releasing. A small race remains and is worth the simplicity.
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = probe.port;
    await probe.close();

    server = await Process.start(
      'uv',
      [
        'run',
        'uvicorn',
        'app.main:app',
        '--host',
        '127.0.0.1',
        '--port',
        '$port',
        '--log-level',
        'warning',
      ],
      workingDirectory: serverDirectory,
      environment: {
        // In memory, so the suite leaves no database behind and each run
        // starts from nothing.
        'SYNC_DB_PATH': ':memory:',
        'SYNC_ENABLED': 'true',
        'VISION_PROVIDER': 'fake',
      },
    );
    // Drained so the child never blocks on a full pipe; kept for the failure
    // message, because "the server did not start" with no output is useless.
    unawaited(server.exitCode.then((code) => diedWith = code));
    server.stdout.transform(utf8.decoder).listen(output.add);
    server.stderr.transform(utf8.decoder).listen(output.add);

    baseUrl = Uri.parse('http://127.0.0.1:$port/');
    await _waitForHealth(baseUrl, output);
  });

  tearDownAll(() {
    // A server that fell over makes every test after it fail as a lost
    // connection, which says nothing about why.
    expect(diedWith, isNull, reason: 'the server stopped: ${output.join()}');
    server.kill();
  });

  /// One device: its own storage, its own cursor, the same account.
  ({SyncEngine engine, InMemoryWardrobeRepository items, InMemoryEventLog log})
  device(String token) {
    final items = InMemoryWardrobeRepository();
    final log = InMemoryEventLog();
    return (
      engine: SyncEngine(
        items: items,
        events: log,
        remote: HttpSyncRemote(baseUrl: baseUrl, token: token),
        cursor: InMemorySyncCursor(),
      ),
      items: items,
      log: log,
    );
  }

  test('an item saved on one device arrives on the other', () async {
    final token = _token('basic');
    final a = device(token);
    final b = device(token);

    await a.items.save(_item(id: 'tee', name: 'White tee'));
    expect((await a.engine.sync()).succeeded, isTrue);

    expect((await b.engine.sync()).succeeded, isTrue);
    final arrived = await b.items.byId(const ItemId('tee'));
    expect(arrived, isNotNull);
    expect(arrived!.name, 'White tee');
  });

  test('an item survives the round trip byte for byte', () async {
    // The wire test. Anything the Python layer quietly reshapes — a dropped
    // null, a renamed key, a truncated timestamp — shows up here and nowhere
    // else.
    final token = _token('fidelity');
    final a = device(token);
    final b = device(token);

    final original = _item(id: 'jumper', name: 'Wool jumper').copyWith(
      brand: Confident.fromUser('Uniqlo'),
      purchase: PurchaseInfo(priceMinorUnits: 5990, currencyCode: 'EUR'),
      seasons: {Season.winter, Season.autumn},
      tags: {'work', 'favourite'},
      notes: 'the itchy one',
    );
    await a.items.save(original);
    await a.engine.sync();

    await b.engine.sync();
    final arrived = (await b.items.byId(const ItemId('jumper')))!;
    expect(arrived.toJson(), original.toJson());
  });

  test('wears recorded on one device reach the other', () async {
    final token = _token('events');
    final a = device(token);
    final b = device(token);

    await a.items.save(_item(id: 'tee', name: 'White tee'));
    await a.log.append(_worn('e1', DateTime.utc(2026, 8, 1)));
    await a.engine.sync();
    await b.engine.sync();

    expect(await b.log.all(), hasLength(1));
    // And the counters were rebuilt from the log rather than trusted from the
    // item, which is the whole reason events are pulled before items reconcile.
    expect((await b.items.byId(const ItemId('tee')))!.usage.timesWorn, 1);
  });

  test('two devices wearing the same garment do not lose a wear', () async {
    // The case a naive "latest wins" would get wrong: both devices recorded a
    // real wear, and the truth is the union.
    final token = _token('union');
    final a = device(token);
    final b = device(token);

    await a.items.save(_item(id: 'tee', name: 'White tee'));
    await a.engine.sync();
    await b.engine.sync();

    await a.log.append(_worn('a1', DateTime.utc(2026, 8, 1)));
    await b.log.append(_worn('b1', DateTime.utc(2026, 8, 2)));

    await a.engine.sync();
    await b.engine.sync();
    await a.engine.sync();

    expect((await a.items.byId(const ItemId('tee')))!.usage.timesWorn, 2);
    expect((await b.items.byId(const ItemId('tee')))!.usage.timesWorn, 2);
  });

  test(
    'a label reading beats a photo guess, whichever arrived later',
    () async {
      // Provenance, not the clock. This is the rule a plain overwrite destroys,
      // and the reason merging happens on the device rather than on the server.
      final token = _token('provenance');
      final a = device(token);
      final b = device(token);

      await a.items.save(_item(id: 'tee', name: 'White tee'));
      await a.engine.sync();
      await b.engine.sync();

      await a.items.save(
        (await a.items.byId(const ItemId('tee')))!.copyWith(
          composition: Confident(
            FabricComposition(const {Fiber.cotton: 60, Fiber.polyester: 40}),
            confidence: 0.95,
            source: Provenance.tagScan,
          ),
          updatedAt: _later(1),
        ),
      );
      await a.engine.sync();

      // B then makes a *later* but weaker change.
      await b.items.save(
        (await b.items.byId(const ItemId('tee')))!.copyWith(
          composition: Confident(
            FabricComposition(const {Fiber.cotton: 100}),
            confidence: 0.5,
            source: Provenance.aiInference,
          ),
          updatedAt: _later(2),
        ),
      );
      await b.engine.sync();
      await a.engine.sync();
      await b.engine.sync();

      for (final side in [a, b]) {
        final stored = (await side.items.byId(const ItemId('tee')))!;
        expect(stored.composition.source, Provenance.tagScan);
      }
    },
  );

  test('syncing repeatedly changes nothing', () async {
    // Idempotence against the real transport, not against a fake that cannot
    // re-deliver. The server's cursor is inclusive, so a device does receive
    // its own last push back — and must be unmoved by it.
    final token = _token('idempotent');
    final a = device(token);

    await a.items.save(_item(id: 'tee', name: 'White tee'));
    await a.engine.sync();
    final after = (await a.items.byId(const ItemId('tee')))!.toJson();

    await a.engine.sync();
    await a.engine.sync();

    expect((await a.items.byId(const ItemId('tee')))!.toJson(), after);
  });

  test('a wardrobe is not visible to a different token', () async {
    // The isolation property, verified across the whole stack rather than at
    // the store. If this regresses, everyone's wardrobe is everyone's.
    final a = device(_token('mine'));
    final stranger = device(_token('theirs'));

    await a.items.save(_item(id: 'tee', name: 'White tee'));
    await a.engine.sync();

    expect((await stranger.engine.sync()).succeeded, isTrue);
    expect(await stranger.items.byId(const ItemId('tee')), isNull);
  });

  test('a rejected token is reported, not retried forever', () async {
    final short = SyncEngine(
      items: InMemoryWardrobeRepository(),
      events: InMemoryEventLog(),
      remote: HttpSyncRemote(baseUrl: baseUrl, token: 'too-short'),
      cursor: InMemorySyncCursor(),
    );

    final report = await short.sync();
    expect(report.succeeded, isFalse);
    expect(report.failure, isNotNull);
  });

  group('photographs', () {
    // A phone's browser and a desktop, which name the same picture differently:
    // one by key and one by where the file is.
    late Directory folder;

    setUp(() => folder = Directory.systemTemp.createTempSync('sync-e2e-'));
    tearDown(() => folder.deleteSync(recursive: true));

    _PhotoDevice phone(String token) =>
        _PhotoDevice(baseUrl, token, MemoryImageStore());
    _PhotoDevice desktop(String token) =>
        _PhotoDevice(baseUrl, token, FileImageStore.inDirectory(folder));

    final front = _png(200, 30, 30);
    final cutout = _png(30, 200, 30);

    test('a photo and its cutout arrive, and only once', () async {
      final a = desktop(_token('photos'));
      final b = phone(_token('photos'));
      await a.add('tee', front, cutout);

      final sent = await a.sync();
      expect((sent.sent, sent.problem), (2, null));
      final received = await b.sync();
      expect((received.received, received.problem), (2, null));

      final photo = (await b.items.byId(
        const ItemId('tee'),
      ))!.photos.photos.single;
      expect(photo.uri, 'wa-memory:tee-front');
      expect(await b.images.read(photo.uri), front);
      expect(await b.images.read(photo.cutoutUri!), cutout);

      // And again, both of them, twice over.
      for (final device in [a, b, a, b]) {
        device.client.requests.clear();
        final again = await device.sync();
        expect((again.moved, again.problem), (0, null));
        expect(
          device.client.requests.where((r) => r.contains('/images/')),
          isEmpty,
        );
      }
      // One photo each, still, however many names it has been known by.
      for (final device in [a, b]) {
        final tee = (await device.items.byId(const ItemId('tee')))!;
        expect(tee.photos.length, 1);
      }
    });

    test('nothing on the server says where it was kept', () async {
      final a = desktop(_token('paths'));
      await a.add('tee', front, cutout);
      await a.sync();

      final response = await http.get(
        baseUrl.resolve('v1/sync'),
        headers: {'Authorization': 'Bearer ${_token('paths')}'},
      );
      expect(response.body, contains('wa-image:tee-front'));
      expect(response.body, isNot(contains('file:')));
    });

    test('a different token sees none of it', () async {
      final a = phone(_token('photos-mine'));
      await a.add('tee', front, cutout);
      await a.sync();

      final stranger = HttpSyncRemote(
        baseUrl: baseUrl,
        token: _token('photos-theirs'),
      );
      expect((await stranger.listPhotos())!.photos, isEmpty);
      expect(await stranger.getPhoto('tee-front'), isNull);
      stranger.close();
    });

    test('deleting the garment deletes them everywhere', () async {
      final a = desktop(_token('photos-gone'));
      final b = phone(_token('photos-gone'));
      await a.add('tee', front, cutout);
      await a.sync();
      await b.sync();

      // As the app deletes one: a tombstone that names no photos.
      final tee = (await b.items.byId(const ItemId('tee')))!;
      await b.items.save(
        tee.copyWith(
          lifecycle: LifecycleState.removed,
          photos: PhotoSet.empty,
          updatedAt: _later(1),
        ),
      );
      await b.sync();
      expect((await b.remote.listPhotos())!.photos, isEmpty);

      expect(folder.listSync(), hasLength(2));
      final report = await a.sync();
      expect((report.moved, report.problem), (0, null));
      expect(folder.listSync(), isEmpty);
      // And it does not come back from the device that still had it.
      await b.sync();
      expect((await b.remote.listPhotos())!.photos, isEmpty);
    });

    test('a cutout made again replaces the other device\'s', () async {
      final a = desktop(_token('recut'));
      final b = phone(_token('recut'));
      await a.add('tee', front, cutout);
      await a.sync();
      await b.sync();

      final better = _png(30, 30, 200);
      await b.images.save(better, name: 'tee-front-cutout');
      expect((await b.sync()).sent, 1);
      expect((await a.sync()).received, 1);
      final tee = (await a.items.byId(const ItemId('tee')))!;
      expect(await a.images.read(tee.photos.photos.single.cutoutUri!), better);
    });

    test('a file that is not a picture does not stop the others', () async {
      final a = phone(_token('not-a-picture'));
      await a.add('bad', Uint8List.fromList([1, 2, 3]), cutout);
      await a.add('tee', front, cutout);

      final report = await a.sync();
      expect((report.sent, report.refused), (3, 1));
      expect(report.wasCutOff, isFalse);
    });

    test('everything can be removed, and the token is finished', () async {
      final a = phone(_token('wiped'));
      await a.add('tee', front, cutout);
      await a.sync();
      await a.remote.deleteEverything();

      await expectLater(
        a.remote.listPhotos(),
        throwsA(isA<SyncFailure>().having((f) => f.statusCode, 'status', 410)),
      );
      expect(await a.images.read('wa-memory:tee-front'), front);
    });
  });
}

/// A device with photographs, put together as the app's controller does it.
class _PhotoDevice {
  _PhotoDevice(Uri baseUrl, String token, this.images) {
    remote = HttpSyncRemote(baseUrl: baseUrl, token: token, client: client);
    addTearDown(remote.close);
  }

  final ImageStore images;
  final items = InMemoryWardrobeRepository();
  final client = _CountingClient();
  late final HttpSyncRemote remote;
  final _log = InMemoryEventLog();
  final _cursor = InMemorySyncCursor();
  String? _index;

  Future<void> add(String id, Uint8List front, Uint8List cutout) async {
    final uri = await images.save(front, name: '$id-front');
    final cutoutUri = await images.save(cutout, name: '$id-front-cutout');
    await items.save(
      _item(id: id, name: id).copyWith(
        photos: PhotoSet([
          ItemPhoto(
            uri: uri,
            cutoutUri: cutoutUri,
            role: PhotoRole.front,
            capturedAt: _startedAt,
          ),
        ]),
      ),
    );
  }

  Future<PhotoReport> sync() async {
    final report = await SyncEngine(
      items: items,
      events: _log,
      remote: PhotoNamingRemote(remote, items: items, images: () => images),
      cursor: _cursor,
    ).sync();
    expect(report.failure, isNull);
    return PhotoTransfer(
      items: items,
      images: images,
      remote: remote,
      readIndex: () => _index,
      writeIndex: (text) async => _index = text,
    ).run();
  }
}

class _CountingClient extends http.BaseClient {
  final _inner = http.Client();
  final requests = <String>[];

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    requests.add('${request.method} ${request.url.path}');
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}

/// A real one, because the server looks.
Uint8List _png(int r, int g, int b) => img.encodePng(
  img.fill(img.Image(width: 24, height: 32), color: img.ColorRgb8(r, g, b)),
);

/// A wear, recorded now for a day in the past — exactly as the app's recorder
/// builds one. `recordedAt` is what sync selects on, and stamping it with the
/// backdated `occurredAt` would put the event behind the push cursor and
/// strand it, which is the bug this suite found in the first place.
ItemWorn _worn(String id, DateTime occurredAt) => ItemWorn(
  id: EventId(id),
  itemId: const ItemId('tee'),
  occurredAt: occurredAt,
  recordedAt: DateTime.now(),
);

/// When this run started, and the base for every timestamp in it.
///
/// Not a fixed date. A device pushes the items whose `updatedAt` is at or
/// after its own `lastPushedAt` mark, and that mark is stamped from the real
/// clock — so an `updatedAt` hard-coded in the past is silently never pushed.
/// The provenance test below was written with dates a few days ahead, passed
/// while they were still in the future, and began failing on 9 August 2026
/// when the wall clock caught up: neither device pushed its change, so each
/// kept its own and the weaker one "won" on the device that made it.
///
/// A calendar is not a fixture. Everything here is relative to this instant
/// instead, which keeps the ordering the tests actually care about.
final _startedAt = DateTime.now().toUtc();

/// [minutes] after the run started — far enough ahead of any cursor stamped
/// during it that a change is always eligible to be pushed.
DateTime _later(int minutes) => _startedAt.add(Duration(minutes: minutes));

WardrobeItem _item({required String id, required String name}) => WardrobeItem(
  id: ItemId(id),
  name: name,
  type: Confident(
    ItemType.tShirt,
    confidence: 0.9,
    source: Provenance.aiInference,
  ),
  composition: Confident(
    FabricComposition(const {Fiber.cotton: 100}),
    confidence: 0.6,
    source: Provenance.aiInference,
  ),
  colors: Confident(
    ColorPalette([ItemColor.fromHex('#F4F4F2')]),
    confidence: 0.9,
    source: Provenance.aiInference,
  ),
  care: const CareProfile.unknown(),
  addedAt: _startedAt.subtract(const Duration(days: 200)),
  updatedAt: _startedAt,
);

/// A distinct account per test, so one test's wardrobe cannot leak into
/// another's and make a failure look like a sync bug.
String _token(String name) => 'e2e-${name.padRight(40, '0')}';

/// Walks up to find `server/`, so the test works from any working directory.
String _findServerDirectory() {
  var directory = Directory.current.absolute;
  for (var depth = 0; depth < 6; depth++) {
    final candidate = Directory('${directory.path}/server');
    if (File('${candidate.path}/pyproject.toml').existsSync()) {
      return candidate.path;
    }
    final parent = directory.parent;
    if (parent.path == directory.path) break;
    directory = parent;
  }
  throw StateError('could not find server/ from ${Directory.current.path}');
}

Future<void> _waitForHealth(Uri baseUrl, List<String> output) async {
  final client = http.Client();
  final deadline = DateTime.now().add(const Duration(seconds: 60));

  while (DateTime.now().isBefore(deadline)) {
    try {
      final response = await client
          .get(baseUrl.resolve('v1/health'))
          .timeout(const Duration(seconds: 2));
      if (response.statusCode == 200) {
        client.close();
        return;
      }
    } on Exception {
      // Not up yet. Uvicorn takes a second or two to import the app.
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
  }

  client.close();
  throw StateError(
    'the server did not become healthy within 60s. Output:\n'
    '${output.join()}',
  );
}
