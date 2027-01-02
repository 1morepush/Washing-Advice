/// [SyncRemote] over HTTP.
///
/// The counterpart to `/v1/sync` on the server, and deliberately the dumbest
/// object in the sync story: it serialises, sends, decodes, and has no opinion
/// about conflicts. Every reconciliation rule lives in `SyncEngine` and runs on
/// the device, because that is the copy that has to work when there is no
/// network at all.
///
/// It throws on failure rather than returning a result type. `SyncEngine.sync`
/// already catches and turns that into a `SyncReport` — the network being down
/// is the expected case for an offline-first app, and the engine is the one
/// place that should have to say so.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:wardrobe_core/wardrobe_core.dart';

/// A sync could not be completed.
///
/// Implements [RetryableFailure] so `SyncEngine` — which catches this and
/// reports it as a result rather than rethrowing — can carry the distinction
/// out to the screen. Without that the flag below would be set carefully here
/// and thrown away one layer up.
class SyncFailure implements Exception, RetryableFailure {
  const SyncFailure(
    this.message, {
    this.isRetryable = true,
    this.statusCode,
    this.retryAfter,
  });

  final String message;

  /// Whether trying again later is worth it.
  ///
  /// A dropped connection is retryable; a rejected token is not, and telling
  /// someone to try again when their credential is wrong wastes their evening.
  @override
  final bool isRetryable;

  /// The HTTP status behind this, or null when there was no answer at all.
  final int? statusCode;

  /// How long the server asked to be left alone, when it said.
  final Duration? retryAfter;

  @override
  String toString() => message;
}

/// Whether a bearer token may be sent to [server].
///
/// HTTPS anywhere, and plain HTTP only to this machine or a private network:
/// a development server on the laptop, the Android emulator's `10.0.2.2`, a
/// box on the home Wi-Fi. Anything else over plain HTTP would put the only
/// credential to the wardrobe on the wire in the clear, readable by every
/// network between here and the server — and with no revocation, a token
/// read once is a wardrobe read for good.
bool tokenMayTravelTo(Uri server) {
  if (server.scheme == 'https') return true;
  if (server.scheme != 'http') return false;

  final host = server.host.toLowerCase();
  if (host == 'localhost' || host.endsWith('.localhost')) return true;
  // mDNS names — `nas.local` — only resolve on the network you are on.
  if (host.endsWith('.local')) return true;
  if (host == '::1' || host == '[::1]') return true;

  final octets = host.split('.').map(int.tryParse).toList();
  if (octets.length != 4 || octets.any((o) => o == null || o < 0 || o > 255)) {
    return false;
  }
  final [a, b, _, _] = octets.cast<int>();
  return a == 127 || // loopback
      a == 10 ||
      (a == 172 && b >= 16 && b <= 31) ||
      (a == 192 && b == 168) ||
      (a == 169 && b == 254); // link-local
}

/// A picture the server holds, as it lists it.
class RemotePhoto {
  const RemotePhoto({required this.name, required this.sha256});

  final String name;

  /// The digest of its bytes, in lower-case hex.
  final String sha256;
}

/// What the server holds, and the most it will take.
class RemotePhotos {
  const RemotePhotos(this.photos, {this.maxBytes});

  final List<RemotePhoto> photos;
  final int? maxBytes;
}

/// The other end of a sync, for pictures.
///
/// Apart from [SyncRemote], which is the core's and is about records: a server
/// can offer one and not the other, and older ones do.
abstract interface class PhotoRemote {
  /// Everything held for this account, or null from a server too old to hold
  /// photographs.
  Future<RemotePhotos?> listPhotos();

  /// Sends a picture, whose digest is [sha256].
  ///
  /// [replacing] is the digest of the one it takes the place of, or null when
  /// there should not be one. If that is no longer so, the server refuses with
  /// a 412 rather than let this overwrite something it never saw.
  Future<void> putPhoto(
    String name,
    Uint8List bytes, {
    required String sha256,
    String? replacing,
  });

  /// The bytes, or null when there is no such picture any more.
  Future<Uint8List?> getPhoto(String name);

  /// Forgets a picture, provided it is still the one with digest [sha256].
  Future<void> deletePhoto(String name, {required String sha256});
}

class HttpSyncRemote implements SyncRemote, PhotoRemote {
  HttpSyncRemote({
    required this.baseUrl,
    required this.token,
    http.Client? client,
    this.timeout = const Duration(seconds: 90),
  }) : _client = client ?? http.Client();

  final Uri baseUrl;

  /// The bearer credential. Whoever holds it owns the wardrobe.
  final String token;

  /// How long one request may take before it is given up on.
  ///
  /// Without a limit a connection that stalls — a train tunnel, a phone
  /// switching networks mid-request — left the sync sitting on "Syncing…"
  /// with its button disabled until the operating system gave up. Ninety
  /// seconds, the same as the scan calls, because a free-tier host that has
  /// gone to sleep takes the better part of a minute to answer its first
  /// request: thirty, which this once was, failed the first sync after every
  /// idle spell and only worked on the second tap.
  final Duration timeout;

  final http.Client _client;

  Uri get _endpoint => baseUrl.resolve('v1/sync');

  /// The credential goes in a header, never in the URL.
  ///
  /// Query strings are logged by proxies, written to server access logs and
  /// kept in browser history. A bearer token in one is a token in all three.
  Map<String, String> get _headers => {
    'Authorization': 'Bearer $token',
    'Content-Type': 'application/json',
  };

  @override
  Future<SyncPayload> pull({DateTime? since}) async {
    final uri = since == null
        ? _endpoint
        : _endpoint.replace(
            queryParameters: {'since': since.toUtc().toIso8601String()},
          );

    final response = await _send(() => _client.get(uri, headers: _headers));
    final body = _decode(response);

    return SyncPayload(
      items: [
        for (final raw in (body['items'] as List<Object?>? ?? const []))
          WardrobeItem.fromJson(raw! as Map<String, Object?>),
      ],
      events: [
        for (final raw in (body['events'] as List<Object?>? ?? const []))
          WardrobeEvent.fromJson(raw! as Map<String, Object?>),
      ],
      // The server's clock as it gathered the answer, which is what the
      // engine records as the cursor. Left out, it used the later time of
      // the push instead — and anything another device sent in between was
      // never asked for again.
      serverTime: switch (body['serverTime']) {
        final String text => DateTime.parse(text).toUtc(),
        _ => null,
      },
    );
  }

  @override
  Future<DateTime> push(SyncPayload payload) async {
    final response = await _send(
      () => _client.post(
        _endpoint,
        headers: _headers,
        body: jsonEncode({
          'items': [for (final item in payload.items) item.toJson()],
          'events': [for (final event in payload.events) event.toJson()],
        }),
      ),
    );

    final accepted = _decode(response)['acceptedAt'];
    if (accepted is! String) {
      throw const SyncFailure(
        'The server did not say when it accepted the changes.',
        // Not retryable: the same request will get the same malformed answer,
        // and advancing the cursor without a real timestamp would skip data.
        isRetryable: false,
      );
    }
    return DateTime.parse(accepted).toUtc();
  }

  Uri _photo(String name) => _endpoint.resolve('sync/images/$name');

  Map<String, String> get _authorization => {'Authorization': 'Bearer $token'};

  @override
  Future<RemotePhotos?> listPhotos() async {
    final http.Response response;
    try {
      response = await _send(
        () => _client.get(
          _endpoint.resolve('sync/images'),
          headers: _authorization,
        ),
      );
    } on SyncFailure catch (failure) {
      // Only asked after records have gone through, so this is not a server
      // without sync: it is one from before photographs could be.
      if (failure.statusCode == 404 || failure.statusCode == 405) return null;
      rethrow;
    }

    final body = _decode(response);
    try {
      return RemotePhotos([
        for (final raw in body['images']! as List<Object?>)
          RemotePhoto(
            name: (raw! as Map<String, Object?>)['name']! as String,
            sha256: (raw as Map<String, Object?>)['sha256']! as String,
          ),
      ], maxBytes: body['maxImageBytes'] as int?);
    } on TypeError {
      throw const SyncFailure(
        'The server sent something this app could not read.',
        isRetryable: false,
      );
    }
  }

  @override
  Future<void> putPhoto(
    String name,
    Uint8List bytes, {
    required String sha256,
    String? replacing,
  }) => _send(
    () => _client.put(
      _photo(name),
      headers: {
        ..._authorization,
        'Content-Type': 'application/octet-stream',
        'X-Content-SHA256': sha256,
        if (replacing == null)
          'If-None-Match': '*'
        else
          'If-Match': '"$replacing"',
      },
      body: bytes,
    ),
  );

  @override
  Future<Uint8List?> getPhoto(String name) async {
    try {
      final response = await _send(
        () => _client.get(_photo(name), headers: _authorization),
      );
      return response.bodyBytes;
    } on SyncFailure catch (failure) {
      if (failure.statusCode == 404) return null;
      rethrow;
    }
  }

  @override
  Future<void> deletePhoto(String name, {required String sha256}) => _send(
    () => _client.delete(
      _photo(name),
      headers: {..._authorization, 'If-Match': '"$sha256"'},
    ),
  );

  /// Removes everything this account has on the server, and retires its token.
  Future<void> deleteEverything() =>
      _send(() => _client.delete(_endpoint, headers: _authorization));

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(timeout);
    } on TimeoutException {
      throw const SyncFailure('The server did not answer in time.');
    } on Exception catch (error) {
      throw SyncFailure('Could not reach the server: $error');
    }

    final code = response.statusCode;
    if (code >= 200 && code < 300) return response;

    final seconds = int.tryParse(response.headers['retry-after'] ?? '');
    final wait = seconds == null ? null : Duration(seconds: seconds);

    final (message, isRetryable) = switch (code) {
      401 => ('The sync token was rejected. Check it in Settings.', false),
      404 => ('This server does not offer sync.', false),
      410 => (
        'This synced wardrobe was deleted from the server. What is on this '
            'device is untouched. To sync again, unlink this device below, then '
            'link it afresh.',
        false,
      ),
      // The engine already sends changes in pieces well under the server's
      // default ceiling, so this means the server has been configured to
      // take fewer than a piece holds. Retrying sends the same piece and
      // gets the same answer; the fix is on the server.
      413 => (
        'The server is set to accept fewer changes at once than this app '
            'sends. Raise its sync limit.',
        false,
      ),
      // The limit by the minute and the one by the day are the same status,
      // and only one of them is over before anybody has noticed.
      429 when wait != null && wait.inMinutes >= 5 => (
        'This is as much as the server allows for now. It takes more in '
            'about ${_roughly(wait)}.',
        true,
      ),
      429 => ('The server asked for a pause before syncing more.', true),
      507 => ('The server has no room left for this wardrobe.', false),
      // 5xx is the server's problem and is worth retrying; anything else in
      // the 4xx range is this client sending something wrong, and retrying an
      // identical bad request forever is how a battery gets flattened. The
      // body is not included: it may quote back what was sent.
      >= 500 => ('The server had a problem (HTTP $code).', true),
      _ => ('The server refused the request (HTTP $code).', false),
    };
    throw SyncFailure(
      message,
      isRetryable: isRetryable,
      statusCode: code,
      retryAfter: wait,
    );
  }

  Map<String, Object?> _decode(http.Response response) {
    try {
      return jsonDecode(response.body) as Map<String, Object?>;
    } on Exception {
      throw const SyncFailure(
        'The server sent something this app could not read.',
        isRetryable: false,
      );
    }
  }

  void close() => _client.close();
}

String _roughly(Duration wait) {
  final hours = (wait.inMinutes / 60).round();
  return switch (hours) {
    0 => '${wait.inMinutes} minutes',
    1 => 'an hour',
    _ => '$hours hours',
  };
}
