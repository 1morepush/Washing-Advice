import 'package:flutter/material.dart';

/// Makes every word under it [scale] times the size it would have been, on top
/// of whatever the phone asks for.
class TextSizeScope extends StatelessWidget {
  const TextSizeScope({required this.scale, required this.child, super.key});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return MediaQuery(
      // Always here, whatever the scale, so changing it does not rebuild the
      // app from nothing under the person choosing.
      data: scale == 1
          ? media
          : media.copyWith(textScaler: _Scaled(media.textScaler, scale)),
      child: child,
    );
  }
}

/// Keeps the phone's own curve, which on Android grows small words more than
/// large ones.
@immutable
class _Scaled extends TextScaler {
  const _Scaled(this.phone, this.by);

  final TextScaler phone;
  final double by;

  @override
  double scale(double fontSize) => phone.scale(fontSize) * by;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => phone.textScaleFactor * by;

  @override
  bool operator ==(Object other) =>
      other is _Scaled && other.phone == phone && other.by == by;

  @override
  int get hashCode => Object.hash(phone, by);
}
