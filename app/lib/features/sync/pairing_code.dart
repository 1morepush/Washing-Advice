/// The code one device hands another so that both sync the same wardrobe.
///
/// It holds the two things the second device needs and nothing else: where the
/// server is, and the sync token. It is written as `WA1-` and a run of letters,
/// so that it survives being sent in a message and pasted, and the `1` is a
/// version so that a later format can be told apart from a damaged one.
///
/// **It is a secret.** It contains the token, and whoever has the token has the
/// wardrobe. That is why [linkFor] puts it after the `#`: a browser never sends
/// that part of an address to the server it is asking for the page.
///
/// Everything here is strict on purpose. A code arrives from outside, possibly
/// from somebody who wants this wardrobe, and a token that differs by one
/// letter is not an error to the server but a different, empty account.
library;

import 'dart:convert';

import '../../data/api/http_sync_remote.dart' show tokenMayTravelTo;

/// A code that will not be used, and why, in words for the screen.
class PairingCodeException implements Exception {
  const PairingCodeException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// A token a server would take: 32 characters or more, and nothing that cannot
/// travel in a header.
bool isUsableToken(String token) =>
    RegExp(r'^[\x21-\x7e]{32,512}$').hasMatch(token);

/// Whether two addresses are the same server, however the slash was typed.
bool sameServer(Uri a, Uri b) {
  String path(Uri uri) => uri.path.replaceFirst(RegExp(r'/+$'), '');
  return a.scheme == b.scheme &&
      a.host.toLowerCase() == b.host.toLowerCase() &&
      a.port == b.port &&
      path(a) == path(b);
}

/// Whether [server] means "this same device", which on another one is another
/// device.
bool isLoopback(Uri server) {
  final host = server.host.toLowerCase();
  return host == 'localhost' ||
      host.endsWith('.localhost') ||
      host.startsWith('127.') ||
      host == '::1' ||
      host == '10.0.2.2';
}

final class PairingCode {
  const PairingCode._(this.server, this.token);

  /// Checks the parts by the same rules a code from outside is held to, so a
  /// device cannot show a code that the other will refuse.
  factory PairingCode({required Uri server, required String token}) {
    _checkServer(server);
    if (!isUsableToken(token)) {
      throw const PairingCodeException(
        'The sync token in this code is not one a server would accept.',
      );
    }
    return PairingCode._(server, token);
  }

  /// From the two things somebody typed by hand, for when neither the camera
  /// nor the clipboard will do. [key] is a [typedKey], with or without its gaps.
  factory PairingCode.typed({required Uri server, required String key}) {
    final packed = key.replaceAll(RegExp(r'\s'), '');
    // A phone keyboard starts a line with a capital. The keys made here have
    // none, so the lower-case reading is tried too.
    for (final text in {packed, packed.toLowerCase()}) {
      final at = text.length - _checkLetters;
      if (at <= 0) break;
      final token = text.substring(0, at);
      if (text.substring(at) == _check(token)) {
        return PairingCode(server: server, token: token);
      }
    }
    // Said, rather than used: one wrong letter is another, empty account.
    throw const PairingCodeException(
      'That key has a letter wrong or missing. Compare it with the other '
      'device, four at a time.',
    );
  }

  /// Reads a code, or a whole link with a code at the end of it.
  factory PairingCode.parse(String text) {
    // A message app wraps a long line, and copying it back brings the breaks.
    final packed = text.replaceAll(RegExp(r'\s'), '');
    if (packed.isEmpty) {
      throw const PairingCodeException('Paste the code from the other device.');
    }
    if (packed.length > _longest) throw _notACode;

    final match = _shape.firstMatch(packed);
    if (match == null) throw _notACode;
    if (match[1] != '$_version') {
      throw const PairingCodeException(
        'This code was made by a newer version of the app. Update this device, '
        'then try again.',
      );
    }

    final List<int> bytes;
    try {
      bytes = base64Url.decode(base64Url.normalize(match[2]!));
    } on FormatException {
      throw _damaged;
    }
    if (bytes.length <= 4) throw _damaged;

    final body = bytes.sublist(0, bytes.length - 4);
    final sum = bytes.sublist(bytes.length - 4);
    final expected = _checksum(body);
    for (var i = 0; i < 4; i++) {
      if (sum[i] != expected[i]) throw _damaged;
    }

    final Object? json;
    try {
      json = jsonDecode(utf8.decode(body));
    } on FormatException {
      throw _damaged;
    }
    // Exactly the two fields of version 1. Anything more is something this
    // build would be ignoring, and it is not for it to guess what.
    if (json case {
      's': final String server,
      't': final String token,
    } when json.length == 2) {
      final address = Uri.tryParse(server);
      if (address == null) throw _badServer;
      return PairingCode(server: address, token: token);
    }
    throw _damaged;
  }

  final Uri server;
  final String token;

  static const _version = 1;
  static const _longest = 2048;
  static final _shape = RegExp(
    r'^(?:https?://[^#]*#/link/)?WA(\d{1,4})-([A-Za-z0-9_-]+)=*$',
  );

  static const _notACode = PairingCodeException(
    'That is not a Washing Advice code. It starts with WA1- and comes from '
    '"Link a device" on your other device.',
  );
  static const _damaged = PairingCodeException(
    'Part of that code is missing or changed. Copy the whole of it again.',
  );
  static const _badServer = PairingCodeException(
    'The server address in this code is not one the app can use.',
  );

  /// Whether [text] looks like one of these, good or not. For a field that
  /// expects something else, so a code pasted there is not taken for it.
  static bool looksLikeOne(String text) => RegExp(
    r'^(?:https?://[^#]*#/link/)?WA\d{1,4}-',
  ).hasMatch(text.replaceAll(RegExp(r'\s'), ''));

  static void _checkServer(Uri server) {
    if ((server.scheme != 'https' && server.scheme != 'http') ||
        // Plain letters only. An address is about to be shown to somebody who
        // is asked to recognise it, and a name in lookalike letters is how that
        // question is made to get the wrong answer.
        !RegExp(r'^[A-Za-z0-9.:-]+$').hasMatch(server.host) ||
        server.userInfo.isNotEmpty ||
        server.hasQuery ||
        server.hasFragment) {
      throw _badServer;
    }
    if (!tokenMayTravelTo(server)) {
      throw const PairingCodeException(
        'The server in this code starts with http://, which would send your '
        'sync token unencrypted. It has to be an https:// address, or a '
        'server on your own home network.',
      );
    }
  }

  String encode() {
    final body = utf8.encode(jsonEncode({'s': '$server', 't': token}));
    final text = base64Url.encode([...body, ..._checksum(body)]);
    return 'WA$_version-${text.replaceAll('=', '')}';
  }

  /// The token in fours with a check at the end, for reading off one screen and
  /// typing into another. [PairingCode.typed] reads it back.
  String get typedKey => '$token${_check(token)}'
      .replaceAllMapped(RegExp('.{4}'), (four) => '${four[0]} ')
      .trim();

  static const _checkLetters = 4;

  static String _check(String token) {
    final sum = _checksum(utf8.encode(token));
    // 31 letters and digits, leaving out the ones that look like another.
    const letters = 'abcdefghjkmnpqrstuvwxyz23456789';
    var number = (sum[0] << 24 | sum[1] << 16 | sum[2] << 8 | sum[3]) >>> 0;
    var text = '';
    for (var i = 0; i < _checkLetters; i++) {
      text += letters[number % letters.length];
      number ~/= letters.length;
    }
    return text;
  }

  /// A link that opens the app at [app] with this code in hand.
  String linkFor(Uri app) => '${app.removeFragment()}#/link/${encode()}';

  /// Never the token: this ends up in logs and test failures.
  @override
  String toString() => 'PairingCode($server)';
}

/// CRC-32. It catches a code that was cut short or mistyped, and is no defence
/// against one made on purpose: that is what asking the person is for.
List<int> _checksum(List<int> bytes) {
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc.isOdd ? (crc >>> 1) ^ 0xedb88320 : crc >>> 1;
    }
  }
  crc = (crc ^ 0xffffffff) & 0xffffffff;
  return [
    (crc >>> 24) & 0xff,
    (crc >>> 16) & 0xff,
    (crc >>> 8) & 0xff,
    crc & 0xff,
  ];
}
