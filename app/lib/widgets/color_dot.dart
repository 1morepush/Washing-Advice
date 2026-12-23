/// A round sample of a color, with an edge so that white shows on white.
library;

import 'package:flutter/material.dart';

class ColorDot extends StatelessWidget {
  const ColorDot(this.color, {this.size = 18, super.key});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color,
      shape: BoxShape.circle,
      border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
    ),
  );
}
