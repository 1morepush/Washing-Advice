/// Reads a QR code out of a picture.
library;

import 'dart:typed_data';

import 'package:zxing2/qrcode.dart';

/// What the QR code in a [width] by [height] picture says, or null if none can
/// be read in it. [rgba] is four bytes a pixel.
///
/// Null is the ordinary answer: it is asked several times a second, and most
/// pictures are of a hand on its way to pointing a phone at a screen.
String? readQr(Uint8List rgba, int width, int height) {
  if (width <= 0 || height <= 0 || rgba.length != width * height * 4) {
    return null;
  }
  // Red and blue trade places on the way in. Only the brightness is used, and
  // the two count the same towards it.
  final pixels = Int32List.view(
    rgba.buffer,
    rgba.offsetInBytes,
    width * height,
  );
  try {
    final source = RGBLuminanceSource(width, height, pixels);
    return QRCodeReader().decode(BinaryBitmap(HybridBinarizer(source))).text;
  } on Object {
    // Nothing there, or too blurred to be sure of. A damaged reading never gets
    // this far: the code corrects itself or fails.
    return null;
  }
}
