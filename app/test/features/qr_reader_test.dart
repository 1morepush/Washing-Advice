/// The app reads back its own squares, as a phone pointed at a screen sees them.
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:qr/qr.dart';
import 'package:washing_advice/features/sync/pairing_code.dart';
import 'package:washing_advice/features/sync/qr_reader.dart';

final _code = PairingCode(
  server: Uri.parse('https://washing-advice.onrender.com/'),
  token: 'x1' * 24,
);
final _link = _code.linkFor(
  Uri.parse('https://1morepush.github.io/Washing-Advice/'),
);

/// The square as qr_view.dart draws it, in the middle of a 640 pixel picture.
img.Image _picture({int module = 7, int ink = 20, int paper = 235}) {
  final qr = QrImage(
    QrCode(
      payload: QrPayload.fromString(_link),
      errorCorrectLevel: QrErrorCorrectLevel.low,
    ),
  );
  final picture = img.Image(width: 640, height: 640, numChannels: 4);
  img.fill(picture, color: img.ColorRgba8(paper, paper, paper, 255));
  final start = (640 - qr.moduleCount * module) ~/ 2;
  for (var row = 0; row < qr.moduleCount; row++) {
    for (var column = 0; column < qr.moduleCount; column++) {
      if (!qr.isDark(row, column)) continue;
      img.fillRect(
        picture,
        x1: start + column * module,
        y1: start + row * module,
        x2: start + (column + 1) * module - 1,
        y2: start + (row + 1) * module - 1,
        color: img.ColorRgba8(ink, ink, ink, 255),
      );
    }
  }
  return picture;
}

String? _read(img.Image picture) => readQr(
  picture.convert(numChannels: 4).getBytes(order: img.ChannelOrder.rgba),
  picture.width,
  picture.height,
);

void main() {
  test('a code comes back whole', () {
    final text = _read(_picture());
    expect(text, _link);
    expect(PairingCode.parse(text!).token, _code.token);
  });

  test('held at an angle, out of focus and in poor light', () {
    final turned = img.copyRotate(
      _picture(module: 6, ink: 70, paper: 170),
      angle: 12,
    );
    final square = img.copyResize(turned, width: 640, height: 640);
    expect(_read(img.gaussianBlur(square, radius: 1)), _link);
  });

  test('a picture with no code in it is not an error', () {
    final blank = img.Image(width: 640, height: 640, numChannels: 4);
    expect(_read(blank), isNull);
  });

  test('nor is one of the wrong size', () {
    expect(readQr(Uint8List(0), 0, 0), isNull);
    expect(readQr(Uint8List(16), 640, 640), isNull);
  });
}
