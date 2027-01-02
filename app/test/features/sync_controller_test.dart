/// The app's sync wiring.
///
/// The reconciliation is the core's and is tested there, against a fake remote
/// and against the real server. What is under test here is what the app adds:
/// cursor persistence, the state a screen renders, and the credential handling
/// that is easy to get subtly wrong.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/sync/photo_transfer.dart';
import 'package:washing_advice/features/sync/sync_controller.dart';
import 'package:washing_advice/widgets/stored_image.dart';

void main() {
  late SettingsStore settings;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(await SharedPreferences.getInstance());

    container = ProviderContainer(
      overrides: [
        settingsStoreProvider.overrideWithValue(settings),
        wardrobeRepositoryProvider.overrideWithValue(
          InMemoryWardrobeRepository(),
        ),
        eventLogProvider.overrideWithValue(InMemoryEventLog()),
      ],
    );
  });

  tearDown(() => container.dispose());

  SyncController controller() =>
      container.read(syncControllerProvider.notifier);

  group('setting up', () {
    test('an unconfigured app is off, which is not a failure', () {
      // Most installs never turn sync on. Rendering that as an error state
      // would be telling people something is broken when nothing is.
      expect(container.read(syncControllerProvider), isA<SyncOff>());
    });

    test('saving a token turns it on', () async {
      await controller().setToken('a' * 48);

      expect(container.read(syncControllerProvider), isA<SyncIdle>());
      expect(settings.syncToken, 'a' * 48);
    });

    test('whitespace around a pasted token is trimmed', () async {
      // Pasting from a password manager or an email routinely brings a newline
      // with it, and a token that differs by one character is a different
      // account with an empty wardrobe.
      await controller().setToken('  ${'b' * 48}\n');

      expect(settings.syncToken, 'b' * 48);
    });

    test('an empty token clears it rather than storing nothing', () async {
      await controller().setToken('c' * 48);
      await controller().setToken('   ');

      expect(settings.syncToken, isNull);
      expect(container.read(syncControllerProvider), isA<SyncOff>());
    });

    test('changing the token forgets the cursors', () async {
      // Cursors belong to an account. Carried across a change of credential,
      // the first pull would ask a brand-new account for "everything since
      // yesterday" and receive nothing, leaving the device looking synced and
      // empty.
      await settings.setCursors(
        at: DateTime.utc(2026, 8, 1),
        localAt: DateTime.utc(2026, 8, 1),
      );

      await controller().setToken('d' * 48);

      expect(settings.syncedAt, isNull);
      expect(settings.pushedAt, isNull);
    });
  });

  group('the generated token', () {
    test('is long enough for the server to accept', () {
      // The server enforces a 32-character floor. A client that generated
      // something shorter would fail on every request with a message about the
      // token, which reads as "your token is wrong" rather than "this app is".
      expect(SyncController.generateToken().length, greaterThanOrEqualTo(32));
    });

    test('is not the same twice', () {
      final tokens = {
        for (var i = 0; i < 50; i++) SyncController.generateToken(),
      };
      expect(tokens, hasLength(50));
    });

    test('uses only characters that survive being pasted', () {
      // Typed out, read aloud, and copied between devices. Anything that a
      // mail client might reflow or a shell might interpret is a support
      // problem waiting to happen.
      expect(SyncController.generateToken(), matches(RegExp(r'^[a-z0-9]+$')));
    });

    test('draws from the source it is given', () {
      // Pinning that the alphabet is applied, so a future change to it cannot
      // silently shrink the space.
      final fixed = SyncController.generateToken(_ZeroRandom());
      expect(fixed, matches(RegExp(r'^a+$')));
    });
  });

  group('cursors', () {
    test('round-trip through storage as UTC', () async {
      final cursor = SettingsSyncCursor(settings);
      await cursor.record(
        DateTime.utc(2026, 8, 5, 12),
        localAt: DateTime.utc(2026, 8, 5, 11, 55),
      );

      expect(await cursor.lastSyncedAt(), DateTime.utc(2026, 8, 5, 12));
      expect(await cursor.lastPushedAt(), DateTime.utc(2026, 8, 5, 11, 55));
    });

    test('a local time is stored as UTC, not as wall clock', () async {
      // The two cursors are compared against timestamps that are always UTC.
      // Storing a local one would reintroduce a skew of exactly the offset.
      final cursor = SettingsSyncCursor(settings);
      final local = DateTime(2026, 8, 5, 12);
      await cursor.record(local, localAt: local);

      expect((await cursor.lastSyncedAt())!.isUtc, isTrue);
      expect(await cursor.lastSyncedAt(), local.toUtc());
    });

    test('the remote cursor can advance without the local one', () async {
      // Which is exactly what a pull-only run does.
      final cursor = SettingsSyncCursor(settings);
      await cursor.record(
        DateTime.utc(2026, 8, 1),
        localAt: DateTime.utc(2026, 8, 1),
      );
      await cursor.record(DateTime.utc(2026, 8, 2));

      expect(await cursor.lastSyncedAt(), DateTime.utc(2026, 8, 2));
      expect(await cursor.lastPushedAt(), DateTime.utc(2026, 8, 1));
    });

    test('survive a new store over the same preferences', () async {
      await SettingsSyncCursor(
        settings,
      ).record(DateTime.utc(2026, 8, 5), localAt: DateTime.utc(2026, 8, 5));

      final reopened = SettingsStore(await SharedPreferences.getInstance());
      expect(reopened.syncedAt, DateTime.utc(2026, 8, 5));
    });
  });

  test('running with no token does nothing rather than throwing', () async {
    expect(await controller().run(), isFalse);
    expect(container.read(syncControllerProvider), isA<SyncOff>());
  });

  test('a second run while one is in flight is refused', () async {
    // The app resuming while "Sync now" is mid-tap would otherwise start two
    // engines over the same cursor, pushing the same changes twice and
    // racing each other to record where they got to.
    await controller().setToken('e' * 48);
    container.read(backendUrlProvider.notifier).state = 'http://127.0.0.1:9/';

    final first = controller().run();
    final second = await controller().run();

    expect(second, isFalse);
    await first;
    // And the first one still finishes, so the button comes back.
    expect(container.read(syncControllerProvider), isA<SyncFailed>());
  });

  test(
    'a public server over plain http is refused before the token leaves',
    () async {
      await controller().setToken('e' * 48);
      container.read(backendUrlProvider.notifier).state =
          'http://washing.example.com/';

      expect(await controller().run(), isFalse);

      final state = container.read(syncControllerProvider) as SyncFailed;
      expect(state.message, contains('https://'));
      // Not retryable: the same address will be refused the same way, and the
      // fix is the user's, in the address field.
      expect(state.isRetryable, isFalse);
    },
  );

  test('an unreachable server is reported, not thrown', () async {
    // Offline-first: a dead network is the expected case, and it must not
    // become an exception every caller has to wrap.
    await controller().setToken('e' * 48);
    container.read(backendUrlProvider.notifier).state =
        'http://127.0.0.1:9/'; // Discard port: refuses immediately.

    expect(await controller().run(), isFalse);
    expect(container.read(syncControllerProvider), isA<SyncFailed>());
  });

  group('with a server that answers', () {
    late _LocalServer server;
    late MemoryImageStore images;
    late InMemoryWardrobeRepository items;
    late ProviderContainer linked;

    setUp(() async {
      server = await _LocalServer.start();
      addTearDown(server.stop);
      images = MemoryImageStore();
      items = InMemoryWardrobeRepository();
      linked = ProviderContainer(
        overrides: [
          settingsStoreProvider.overrideWithValue(settings),
          wardrobeRepositoryProvider.overrideWithValue(items),
          eventLogProvider.overrideWithValue(InMemoryEventLog()),
          outfitRepositoryProvider.overrideWithValue(
            InMemoryOutfitRepository(),
          ),
          listingRepositoryProvider.overrideWithValue(
            InMemoryListingRepository(),
          ),
          imageStoreProvider.overrideWithValue(images),
        ],
      );
      addTearDown(linked.dispose);
      await linked.read(syncControllerProvider.notifier).setToken('e' * 48);
      linked.read(backendUrlProvider.notifier).state = server.url;
      await items.save(_tee);
    });

    Future<bool> run() => linked.read(syncControllerProvider.notifier).run();

    test('records and then photos, with progress', () async {
      server.photo = [1, 2, 3];
      final seen = <String>[];
      linked.listen(syncControllerProvider, (_, next) {
        if (next case SyncRunning(:final photos?)) seen.add(photos.label);
      });

      expect(await run(), isTrue);

      final done = linked.read(syncControllerProvider) as SyncDone;
      expect(done.photos.received, 1);
      expect(await images.read('wa-memory:tee-front'), [1, 2, 3]);
      expect(linked.read(arrivedImagesProvider), 1);
      expect(seen.first, contains('Checking photos'));
      expect(seen.last, contains('1 of 1'));
      expect(settings.photoIndex, contains('tee-front'));
    });

    test('a server too old for photos still syncs the records', () async {
      server.photosStatus = 404;
      expect(await run(), isTrue);
      final done = linked.read(syncControllerProvider) as SyncDone;
      expect(done.report.pushed, 1);
      expect(done.photos.unsupported, isTrue);
    });

    test('photos cut off is a failure worth another go', () async {
      server.photosStatus = 503;
      expect(await run(), isFalse);
      final failed = linked.read(syncControllerProvider) as SyncFailed;
      expect(failed.isRetryable, isTrue);
      expect(failed.message, startsWith('Your garments are synced, but not'));
      // And they are: the next run does not send them again.
      expect(settings.pushedAt, isNotNull);
    });

    test('a token changed meanwhile keeps nothing of the old one', () async {
      final reached = Completer<void>();
      final release = Completer<void>();
      server.onPhotos = () {
        reached.complete();
        return release.future;
      };
      final running = run();
      await reached.future;

      await linked.read(syncControllerProvider.notifier).setToken('f' * 48);
      release.complete();

      expect(await running, isFalse);
      expect(linked.read(syncControllerProvider), isA<SyncIdle>());
      expect(settings.syncedAt, isNull);
      expect(settings.photoIndex, isNull);
    });

    test('deleting from the server unlinks, and only when it worked', () async {
      final sync = linked.read(syncControllerProvider.notifier);
      await run();

      server.deleteStatus = 503;
      expect(await sync.deleteFromServer(), isNotNull);
      expect(linked.read(syncTokenProvider), isNotNull);
      expect(linked.read(syncControllerProvider), isA<SyncIdle>());

      // Deleted by an earlier try whose answer was lost is deleted.
      server.deleteStatus = 410;
      expect(await sync.deleteFromServer(), isNull);
      expect(linked.read(syncTokenProvider), isNull);
      expect(linked.read(syncControllerProvider), isA<SyncOff>());
      expect(await items.byId(_tee.id), isNotNull);
    });

    test('with its pictures out of reach, garments are left pointing at '
        'them', () async {
      // One launch on which the picture store would not open.
      server.photo = [1, 2, 3];
      final without = ProviderContainer(
        overrides: [
          settingsStoreProvider.overrideWithValue(settings),
          wardrobeRepositoryProvider.overrideWithValue(items),
          eventLogProvider.overrideWithValue(InMemoryEventLog()),
          outfitRepositoryProvider.overrideWithValue(
            InMemoryOutfitRepository(),
          ),
          listingRepositoryProvider.overrideWithValue(
            InMemoryListingRepository(),
          ),
          imageStoreProvider.overrideWithValue(TemporaryImageStore()),
        ],
      );
      addTearDown(without.dispose);
      without.read(backendUrlProvider.notifier).state = server.url;
      final kept = _tee.copyWith(
        photos: PhotoSet([
          ItemPhoto(
            uri: 'wa-image:tee-front',
            role: PhotoRole.front,
            capturedAt: DateTime.utc(2026),
          ),
        ]),
      );
      await items.save(kept);

      expect(await without.read(syncControllerProvider.notifier).run(), isTrue);
      final after = (await items.byId(_tee.id))!;
      expect(after.photos.photos.first.uri, 'wa-image:tee-front');
    });

    test('another server is sent everything', () async {
      // The same token, moved from a hosted server to one at home. Sent only
      // what changed since, the new one would hold almost nothing.
      await run();
      expect(server.pushed, 1);
      await run();
      final before = server.pushed;

      final home = await _LocalServer.start();
      addTearDown(home.stop);
      linked.read(backendUrlProvider.notifier).state = home.url;
      // Long after, so that the garment is not itself a recent change.
      await settings.setCursors(
        at: DateTime.utc(2099),
        localAt: DateTime.utc(2099),
      );
      await run();
      expect(home.pushed, 1);
      expect(server.pushed, before);
    });
  });

  test('what is said about photos', () {
    expect(const PhotoReport().problem, isNull);
    expect(const PhotoReport().summary, isNull);
    expect(
      const PhotoReport(sent: 1, received: 2).summary,
      '2 photos received, 1 photo sent.',
    );
  });
}

final _tee = WardrobeItem(
  id: const ItemId('tee'),
  name: 'White tee',
  type: Confident.fromUser(ItemType.tShirt),
  composition: Confident.fromUser(FabricComposition(const {Fiber.cotton: 100})),
  colors: Confident.fromUser(ColorPalette([ItemColor.fromHex('#F4F4F2')])),
  care: const CareProfile.unknown(),
  photos: PhotoSet([
    ItemPhoto(
      uri: 'wa-memory:tee-front',
      role: PhotoRole.front,
      capturedAt: DateTime.utc(2026, 8),
    ),
  ]),
  addedAt: DateTime.utc(2026, 8),
  updatedAt: DateTime.utc(2026, 8),
);

/// Just enough of a server to run the controller's own HTTP against.
class _LocalServer {
  _LocalServer(this._http) {
    _http.listen(_answer);
  }

  static Future<_LocalServer> start() async =>
      _LocalServer(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _http;
  String get url => 'http://127.0.0.1:${_http.port}/';

  List<int>? photo;
  int photosStatus = 200;
  Future<void> Function()? onPhotos;
  int deleteStatus = 200;

  /// Records offered in the last push.
  int pushed = 0;

  Future<void> stop() => _http.close(force: true);

  Future<void> _answer(HttpRequest request) async {
    final body = await utf8.decodeStream(request);
    final response = request.response;
    final now = DateTime.now().toUtc().toIso8601String();
    switch ((request.method, request.uri.path)) {
      case ('GET', '/v1/sync'):
        response.write(
          jsonEncode({
            'items': <Object>[],
            'events': <Object>[],
            'serverTime': now,
          }),
        );
      case ('POST', '/v1/sync'):
        final sent = jsonDecode(body) as Map<String, Object?>;
        pushed = (sent['items']! as List).length;
        response.write(jsonEncode({'acceptedAt': now}));
      case ('GET', '/v1/sync/images'):
        await onPhotos?.call();
        response.statusCode = photosStatus;
        response.write(
          jsonEncode({
            'images': [
              if (photo case final bytes?)
                {'name': 'tee-front', 'sha256': '${sha256.convert(bytes)}'},
            ],
          }),
        );
      case ('DELETE', '/v1/sync'):
        response.statusCode = deleteStatus;
      case ('GET', _):
        response.add(photo!);
      case _:
        response.statusCode = 200;
    }
    await response.close();
  }
}

/// Always returns the first symbol, so the alphabet is observable.
class _ZeroRandom implements math.Random {
  @override
  int nextInt(int max) => 0;

  @override
  bool nextBool() => false;

  @override
  double nextDouble() => 0;
}
