/// The HTTP sync client.
///
/// Driven against a stub transport rather than a live server, because what is
/// under test is the client's own behaviour: what it sends, what it decodes,
/// and — the part that matters most — which failures are worth retrying. A
/// separate suite runs the whole thing against the real FastAPI service.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/data/api/http_sync_remote.dart';

void main() {
  late List<http.Request> sent;

  HttpSyncRemote remoteThat(
    http.Response Function(http.Request request) respond, {
    String token = 'a-token-long-enough-to-be-accepted-xxxx',
  }) {
    sent = [];
    return HttpSyncRemote(
      baseUrl: Uri.parse('https://example.invalid/'),
      token: token,
      client: MockClient((request) async {
        sent.add(request);
        return respond(request);
      }),
    );
  }

  http.Response ok(Map<String, Object?> body) =>
      http.Response(jsonEncode(body), 200);

  group('what it sends', () {
    test('the token travels in a header, never in the URL', () async {
      // Query strings end up in proxy logs, server access logs and browser
      // history. A bearer token in one is a token in all three.
      final remote = remoteThat((_) => ok({'items': [], 'events': []}));
      await remote.pull();

      expect(sent.single.headers['Authorization'], startsWith('Bearer '));
      expect(sent.single.url.toString(), isNot(contains('a-token')));
    });

    test('a cursor is sent as UTC', () async {
      // The server compares against its own UTC stamps. Sending a local time
      // would skip exactly the window between the two.
      final remote = remoteThat((_) => ok({'items': [], 'events': []}));
      await remote.pull(since: DateTime.utc(2026, 8, 5, 12).toLocal());

      expect(sent.single.url.queryParameters['since'], endsWith('Z'));
    });

    test('no cursor means no query at all', () async {
      final remote = remoteThat((_) => ok({'items': [], 'events': []}));
      await remote.pull();

      expect(sent.single.url.queryParameters, isEmpty);
    });

    test('the endpoint is resolved beneath the configured base', () async {
      // `resolve` against a base without a trailing slash drops the last
      // segment, which is why the app normalises it. This pins the result.
      final remote = remoteThat((_) => ok({'items': [], 'events': []}));
      await remote.pull();

      expect(sent.single.url.path, '/v1/sync');
    });

    test(
      'a push carries items and events as the core serialises them',
      () async {
        final remote = remoteThat(
          (_) => ok({'acceptedAt': '2026-08-05T12:00:00Z'}),
        );

        await remote.push(SyncPayload(items: [_item()], events: [_event()]));

        final body = jsonDecode(sent.single.body) as Map<String, Object?>;
        expect((body['items']! as List).single, _item().toJson());
        expect((body['events']! as List).single, _event().toJson());
      },
    );
  });

  group('what it makes of the answer', () {
    test('decodes items and events back into domain objects', () async {
      final remote = remoteThat(
        (_) => ok({
          'items': [_item().toJson()],
          'events': [_event().toJson()],
          'serverTime': '2026-08-05T12:00:00Z',
        }),
      );

      final payload = await remote.pull();

      expect(payload.items.single.id, const ItemId('tee'));
      expect(payload.events.single, isA<ItemWorn>());
    });

    test('an empty response is empty, not an error', () async {
      final remote = remoteThat(
        (_) => ok({'serverTime': '2026-08-05T12:00:00Z'}),
      );

      expect((await remote.pull()).isEmpty, isTrue);
    });

    test("the server's own time comes back with a pull, as UTC", () async {
      // It is what the engine records as the cursor. Dropped, the engine
      // used the later time of the push — and anything another device sent
      // in between was never asked for again.
      final remote = remoteThat(
        (_) => ok({
          'items': [],
          'events': [],
          'serverTime': '2026-08-05T12:00:00+02:00',
        }),
      );

      final pulled = await remote.pull();
      expect(pulled.serverTime, DateTime.utc(2026, 8, 5, 10));
      expect(pulled.serverTime!.isUtc, isTrue);
    });

    test('a server that does not say its time is not an error', () async {
      final remote = remoteThat((_) => ok({'items': [], 'events': []}));

      expect((await remote.pull()).serverTime, isNull);
    });

    test('the accepted time comes back as UTC', () async {
      final remote = remoteThat(
        (_) => ok({'acceptedAt': '2026-08-05T12:00:00+02:00'}),
      );

      final at = await remote.push(const SyncPayload());
      expect(at.isUtc, isTrue);
      expect(at, DateTime.utc(2026, 8, 5, 10));
    });
  });

  group('failure, and whether it is worth retrying', () {
    Future<SyncFailure> failureFrom(Future<void> Function() call) async {
      try {
        await call();
      } on SyncFailure catch (failure) {
        return failure;
      }
      fail('expected a SyncFailure');
    }

    test('an unreachable server is retryable', () async {
      final remote = HttpSyncRemote(
        baseUrl: Uri.parse('https://example.invalid/'),
        token: 'a-token-long-enough-to-be-accepted-xxxx',
        client: MockClient((_) async => throw const SocketishError()),
      );

      final failure = await failureFrom(remote.pull);
      expect(failure.isRetryable, isTrue);
    });

    test('a rejected token is not', () async {
      // Retrying an identical bad credential forever flattens a battery and
      // never succeeds. The user has to change something.
      final remote = remoteThat((_) => http.Response('{}', 401));

      final failure = await failureFrom(remote.pull);
      expect(failure.isRetryable, isFalse);
      expect(failure.message, contains('Settings'));
    });

    test('a server without sync is not', () async {
      final remote = remoteThat((_) => http.Response('{}', 404));

      final failure = await failureFrom(remote.pull);
      expect(failure.isRetryable, isFalse);
    });

    test('a server error is', () async {
      final remote = remoteThat((_) => http.Response('boom', 503));

      expect((await failureFrom(remote.pull)).isRetryable, isTrue);
    });

    test('an oversized push is not, and says where the fix is', () async {
      // The engine already sends in pieces well under the server's default
      // ceiling, so a 413 means the server was configured tighter than a
      // piece. The same piece will get the same answer; it used to say the
      // backlog would clear on its own, which it never could.
      final remote = remoteThat((_) => http.Response('{}', 413));

      final failure = await failureFrom(() => remote.push(const SyncPayload()));
      expect(failure.isRetryable, isFalse);
      expect(failure.message, contains('limit'));
    });

    test('a server that never answers is given up on, and retryable', () async {
      // A stalled connection used to leave the sync on "Syncing…" with its
      // button disabled until the operating system gave up.
      final remote = HttpSyncRemote(
        baseUrl: Uri.parse('https://example.invalid/'),
        token: 'a-token-long-enough-to-be-accepted-xxxx',
        client: MockClient((_) => Completer<http.Response>().future),
        timeout: const Duration(milliseconds: 20),
      );

      final failure = await failureFrom(remote.pull);
      expect(failure.isRetryable, isTrue);
      expect(failure.message, contains('in time'));
    });

    test('a malformed body is not', () async {
      final remote = remoteThat((_) => http.Response('not json', 200));

      expect((await failureFrom(remote.pull)).isRetryable, isFalse);
    });

    test(
      'a push with no acceptance time is refused rather than guessed',
      () async {
        // Advancing the cursor to a made-up time would skip whatever was written
        // in between, permanently.
        final remote = remoteThat((_) => ok({'items': 1}));

        final failure = await failureFrom(
          () => remote.push(const SyncPayload()),
        );
        expect(failure.isRetryable, isFalse);
      },
    );

    test('no failure message quotes the response body', () async {
      // The body can echo back what was sent, which for a wardrobe is the
      // user's own data and for a push is potentially the whole payload.
      final remote = remoteThat(
        (_) => http.Response('the secret is hunter2', 500),
      );

      expect(
        (await failureFrom(remote.pull)).message,
        isNot(contains('hunter2')),
      );
    });
  });

  test(
    'the engine turns a failure into a report rather than an exception',
    () async {
      // The contract that matters to every caller: sync is attempted, and a dead
      // network is a result, not something to wrap in a try/catch at each site.
      final items = InMemoryWardrobeRepository();
      final engine = SyncEngine(
        items: items,
        events: InMemoryEventLog(),
        remote: HttpSyncRemote(
          baseUrl: Uri.parse('https://example.invalid/'),
          token: 'a-token-long-enough-to-be-accepted-xxxx',
          client: MockClient((_) async => throw const SocketishError()),
        ),
        cursor: InMemorySyncCursor(),
      );

      final report = await engine.sync();
      expect(report.succeeded, isFalse);
      expect(report.failure, isNotNull);
    },
  );

  group('photographs', () {
    test('a server from before them is told apart from a failure', () async {
      for (final code in [404, 405]) {
        final remote = remoteThat((_) => http.Response('', code));
        expect(await remote.listPhotos(), isNull);
      }
      final remote = remoteThat((_) => http.Response('', 503));
      expect(remote.listPhotos(), throwsA(isA<SyncFailure>()));
    });

    test('one is sent with what it is and what it replaces', () async {
      final remote = remoteThat((_) => ok({}));
      final bytes = Uint8List.fromList([1, 2, 3]);
      await remote.putPhoto('tee-front', bytes, sha256: 'aa');
      await remote.putPhoto('tee-front', bytes, sha256: 'bb', replacing: 'aa');

      expect(sent.first.url.path, '/v1/sync/images/tee-front');
      expect(sent.first.bodyBytes, bytes);
      expect(sent.first.headers['X-Content-SHA256'], 'aa');
      expect(sent.first.headers['If-None-Match'], '*');
      expect(sent.last.headers['If-Match'], '"aa"');
      expect(sent.last.headers, isNot(contains('If-None-Match')));
    });

    test('one that has gone is null', () async {
      final remote = remoteThat((_) => http.Response('', 404));
      expect(await remote.getPhoto('tee-front'), isNull);
    });
  });

  group('being asked to wait', () {
    Future<SyncFailure> refusedFor(String? seconds) async {
      final remote = remoteThat(
        (_) => http.Response('', 429, headers: {'retry-after': ?seconds}),
      );
      try {
        await remote.pull();
      } on SyncFailure catch (failure) {
        return failure;
      }
      throw StateError('it was not refused');
    }

    test('says how long when it is long', () async {
      final failure = await refusedFor('${9 * 3600}');
      expect(failure.isRetryable, isTrue);
      expect(failure.retryAfter, const Duration(hours: 9));
      expect(failure.message, contains('9 hours'));
      expect((await refusedFor('600')).message, contains('10 minutes'));
    });

    test('and only that it is a pause when it is not', () async {
      for (final seconds in ['30', null, 'Wed, 21 Oct 2026 07:28:00 GMT']) {
        expect((await refusedFor(seconds)).message, contains('a pause'));
      }
    });
  });

  group('where a token may be sent', () {
    // The token is the only credential, with no revocation. Over plain HTTP
    // to the open internet it is readable by every network in between.
    for (final url in [
      'https://washing.example.com/',
      'http://localhost:8000/',
      'http://127.0.0.1:8000/',
      'http://10.0.2.2:8000/', // the Android emulator's view of the host
      'http://192.168.1.20:8000/',
      'http://172.20.0.5/',
      'http://nas.local/',
    ]) {
      test('allowed: $url', () {
        expect(tokenMayTravelTo(Uri.parse(url)), isTrue);
      });
    }

    for (final url in [
      'http://washing.example.com/',
      'http://203.0.113.9/',
      'http://172.32.0.1/', // just past the private 172.16/12 block
      'http://192.169.1.1/',
      'ftp://localhost/',
    ]) {
      test('refused: $url', () {
        expect(tokenMayTravelTo(Uri.parse(url)), isFalse);
      });
    }
  });
}

/// Stands in for a socket failure without depending on `dart:io`, so this
/// suite runs on every platform the app targets.
class SocketishError implements Exception {
  const SocketishError();

  @override
  String toString() => 'connection refused';
}

WardrobeItem _item() => WardrobeItem(
  id: const ItemId('tee'),
  name: 'White tee',
  type: Confident(
    ItemType.tShirt,
    confidence: 0.9,
    source: Provenance.aiInference,
  ),
  composition: Confident(
    FabricComposition(const {Fiber.cotton: 100}),
    confidence: 0.9,
    source: Provenance.tagScan,
  ),
  colors: Confident(
    ColorPalette([ItemColor.fromHex('#F4F4F2')]),
    confidence: 0.9,
    source: Provenance.aiInference,
  ),
  care: const CareProfile.unknown(),
  addedAt: DateTime.utc(2026, 1, 1),
  updatedAt: DateTime.utc(2026, 8, 1),
);

ItemWorn _event() => ItemWorn(
  id: const EventId('e1'),
  itemId: const ItemId('tee'),
  occurredAt: DateTime.utc(2026, 8, 1),
);
