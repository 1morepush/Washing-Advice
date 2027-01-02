/// A QR code, drawn.
library;

import 'package:flutter/material.dart';
import 'package:qr/qr.dart';

/// Black on white whatever the theme: plenty of cameras will not read one the
/// other way round. The white border is part of the code, not decoration.
class QrView extends StatefulWidget {
  const QrView({required this.data, required this.label, super.key});

  final String data;

  /// What a screen reader says it is.
  final String label;

  @override
  State<QrView> createState() => _QrViewState();
}

class _QrViewState extends State<QrView> {
  late QrImage _image = _encode();

  QrImage _encode() => QrImage(
    QrCode(
      payload: QrPayload.fromString(widget.data),
      // The code is on a screen: nothing will be torn off it or spilt on it,
      // and fewer squares are bigger squares.
      errorCorrectLevel: QrErrorCorrectLevel.low,
    ),
  );

  @override
  void didUpdateWidget(QrView old) {
    super.didUpdateWidget(old);
    if (old.data != widget.data) _image = _encode();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    image: true,
    label: widget.label,
    child: AspectRatio(
      aspectRatio: 1,
      child: CustomPaint(painter: _QrPainter(_image)),
    ),
  );
}

class _QrPainter extends CustomPainter {
  const _QrPainter(this.image);

  final QrImage image;

  static const _border = 4;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final count = image.moduleCount;
    final side = size.shortestSide / (count + 2 * _border);
    // Without anti-aliasing neighbours meet exactly; with it, hairlines show
    // between them.
    final ink = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    for (var row = 0; row < count; row++) {
      for (var column = 0; column < count; column++) {
        if (!image.isDark(row, column)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (column + _border) * side,
            (row + _border) * side,
            side,
            side,
          ),
          ink,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.image != image;
}
