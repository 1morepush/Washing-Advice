/// The code one device hands another: what is in it, and what is refused.
///
/// A code comes from outside, so most of this is about the ones that are wrong:
/// cut short, altered, from a later version, or made by somebody hoping it will
/// not be looked at closely.
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:washing_advice/features/sync/pairing.dart';
import 'package:washing_advice/features/sync/pairing_code.dart';

final _token = 'k7' * 24;

PairingCode _code([String server = 'https://wash.example.com/']) =>
    PairingCode(server: Uri.parse(server), token: _token);

/// A well-formed code, checksum and all, around whatever body is given. What
/// somebody making one on purpose would send.
String _forge(Object? body) {
  final bytes = utf8.encode(jsonEncode(body));
  var crc = 0xffffffff;
  for (final byte in bytes) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc.isOdd ? (crc >>> 1) ^ 0xedb88320 : crc >>> 1;
    }
  }
  crc ^= 0xffffffff;
  final sum = [
    for (final shift in [24, 16, 8, 0]) (crc >>> shift) & 0xff,
  ];
  return 'WA1-${base64Url.encode([...bytes, ...sum]).replaceAll('=', '')}';
}

Matcher _refused([String? saying]) => throwsA(
  isA<PairingCodeException>().having(
    (e) => e.message,
    'message',
    contains(saying ?? ''),
  ),
);

void main() {
  test('carries the server and the token across', () {
    final read = PairingCode.parse(_code().encode());
    expect(read.server, Uri.parse('https://wash.example.com/'));
    expect(read.token, _token);
  });

  test('the format is pinned: a code in an old message keeps working', () {
    expect(
      _forge({'s': 'https://wash.example.com/', 't': _token}),
      _code().encode(),
    );
  });

  test('reads the whole link as well, and through line breaks', () {
    final link = _code().linkFor(Uri.parse('https://me.github.io/App/'));
    expect(PairingCode.parse(link).token, _token);

    final wrapped = _code().encode().replaceAllMapped(
      RegExp('.{40}'),
      (m) => '${m[0]}\r\n ',
    );
    expect(PairingCode.parse('\n$wrapped\n').token, _token);
  });

  test('in a link, the secret is only ever after the #', () {
    final link = Uri.parse(
      _code().linkFor(Uri.parse('https://me.github.io/App/?x=1#/settings')),
    );
    expect(link.fragment, startsWith('/link/WA1-'));
    expect(link.removeFragment().toString(), 'https://me.github.io/App/?x=1');
  });

  test('says nothing of the token when printed', () {
    expect('${_code()}', isNot(contains(_token)));
  });

  test('a code cut short anywhere is refused', () {
    final whole = _code().encode();
    for (var length = 0; length < whole.length; length++) {
      expect(
        () => PairingCode.parse(whole.substring(0, length)),
        _refused(),
        reason: 'first $length characters',
      );
    }
  });

  test('one changed letter is refused, and never another account', () {
    final whole = _code().encode();
    for (var i = 4; i < whole.length - 1; i++) {
      final swapped = whole[i] == 'A' ? 'B' : 'A';
      expect(
        () => PairingCode.parse(whole.replaceRange(i, i + 1, swapped)),
        _refused(),
        reason: 'letter $i',
      );
    }
  });

  group('typed by hand', () {
    final server = Uri.parse('https://wash.example.com');
    String read(String key) =>
        PairingCode.typed(server: server, key: key).token;

    test('the key comes back, gaps and a capital and all', () {
      final key = _code().typedKey;
      expect(key.split(' ').every((part) => part.length == 4), isTrue);
      expect(read(key), _token);
      expect(read(key.replaceAll(' ', '')), _token);
      expect(read(key.toUpperCase()), _token);
      // One of somebody's own making, where capitals count.
      final own = 'Ab-9' * 9;
      expect(read(PairingCode(server: server, token: own).typedKey), own);
    });

    test('one wrong letter anywhere is refused, and so is a bare token', () {
      final key = _code().typedKey.replaceAll(' ', '');
      for (var i = 0; i < key.length; i++) {
        final wrong = key[i] == 'z' ? 'y' : 'z';
        expect(
          () => read(key.replaceRange(i, i + 1, wrong)),
          _refused('letter wrong'),
          reason: 'letter $i',
        );
        expect(() => read(key.substring(0, i)), _refused());
      }
      expect(() => read(_token), _refused());
    });
  });

  test('a later version says to update, not that it is broken', () {
    final later = _code().encode().replaceFirst('WA1-', 'WA2-');
    expect(() => PairingCode.parse(later), _refused('newer version'));
  });

  test('things that are not codes', () {
    for (final text in [
      '',
      '  ',
      'hello',
      _token,
      'https://example.com',
      'WA1-',
    ]) {
      expect(() => PairingCode.parse(text), _refused(), reason: text);
    }
    expect(() => PairingCode.parse('WA1-${'A' * 5000}'), _refused());
  });

  test('a body of the wrong shape is refused, whoever signed it', () {
    const server = 'https://wash.example.com/';
    for (final body in [
      null,
      <Object?>[],
      'text',
      {'s': server},
      {'t': _token},
      {'s': server, 't': 7},
      {'s': server, 't': _token, 'x': 1},
      {'s': server, 't': 'short'},
      {'s': server, 't': '${'a' * 40}\nX-Other: 1'},
    ]) {
      expect(
        () => PairingCode.parse(_forge(body)),
        _refused(),
        reason: '$body',
      );
    }
  });

  test('a server the app should not talk to is refused', () {
    for (final server in [
      'http://wash.example.com/',
      'ftp://wash.example.com/',
      'javascript:alert(1)',
      'wash.example.com',
      '',
      'https://',
      'https://bank.example@evil.example/',
      'https://evil.example/?next=https://wash.example.com',
      'https://evil.example/#https://wash.example.com',
      // A Cyrillic "а", which looks like the other one.
      'https://w\u0430sh.example.com/',
    ]) {
      expect(
        () => PairingCode.parse(_forge({'s': server, 't': _token})),
        _refused(),
        reason: server,
      );
    }
  });

  test('a home server over plain http is allowed, as sync allows it', () {
    expect(
      PairingCode.parse(_code('http://192.168.1.20:8000').encode()).server.port,
      8000,
    );
  });

  test('the same server, however it was typed', () {
    bool same(String a, String b) => sameServer(Uri.parse(a), Uri.parse(b));
    expect(same('https://a.example', 'https://A.example/'), isTrue);
    expect(same('https://a.example/x', 'https://a.example/x/'), isTrue);
    expect(same('https://a.example', 'http://a.example'), isFalse);
    expect(same('https://a.example', 'https://a.example:444'), isFalse);
    expect(same('https://a.example/x', 'https://a.example/y'), isFalse);
  });

  test('a link always opens the newest app, from an earlier version too', () {
    String root(String page) => '${webAppRoot(Uri.parse(page))}';
    const home = 'https://me.github.io/App/';
    expect(root('$home#/settings'), home);
    expect(root('${home}index.html?latest=1#/x'), home);
    expect(root('${home}v/0.48.1/#/link'), home);
  });
}
