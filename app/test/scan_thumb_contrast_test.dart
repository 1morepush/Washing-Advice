/// A cutout has no background of its own, so it goes on the grey every garment
/// is shown on; a photograph keeps the plain well. In all three appearances.
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washing_advice/core/theme.dart';
import 'package:washing_advice/features/scan/scan_parts.dart';

import 'support/worn_fakes.dart';

void main() {
  for (final MapEntry(key: name, value: theme) in {
    'Light': AppTheme.light(),
    'Dark': AppTheme.dark(),
    'AMOLED': AppTheme.amoled(),
  }.entries) {
    testWidgets('a cutout and a photograph each get their ground in $name', (
      tester,
    ) async {
      Future<Color> ground({required bool cutout}) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            home: Scaffold(
              body: ScanThumb(image: wornPng, size: 64, cutout: cutout),
            ),
          ),
        );
        return tester
            .widget<ColoredBox>(
              find.descendant(
                of: find.byType(ScanThumb),
                matching: find.byType(ColoredBox),
              ),
            )
            .color;
      }

      final rinse = theme.extension<RinseShape>()!;
      expect(await ground(cutout: true), rinse.garmentTile);
      expect(await ground(cutout: false), rinse.well);
    });
  }
}
