/// The image maths of an on-device cutout, which must match the server's.
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:washing_advice/data/cutout/mask_refine.dart';

/// A mask from rows of '#' (set) and '.' (clear).
Uint8List maskOf(List<String> rows) => Uint8List.fromList([
  for (final row in rows)
    for (final c in row.split('')) c == '#' ? 1 : 0,
]);

List<String> rowsOf(Uint8List mask, int width) => [
  for (var y = 0; y < mask.length ~/ width; y++)
    [
      for (var x = 0; x < width; x++) mask[y * width + x] == 1 ? '#' : '.',
    ].join(),
];

void main() {
  group('boxMean', () {
    test('averages the window, clipped at the frame', () {
      final values = Float32List.fromList([1, 2, 3, 4, 5, 6, 7, 8, 9]);
      final mean = boxMean(values, 3, 3, 1);
      expect(mean[4], closeTo(5, 1e-6)); // centre: all nine
      expect(mean[0], closeTo((1 + 2 + 4 + 5) / 4, 1e-6)); // corner: four
    });
  });

  group('normaliseModelOutput', () {
    test('stretches a decisive answer to 0..1', () {
      final out = normaliseModelOutput(Float32List.fromList([0.1, 0.6, 0.9]))!;
      expect(out.first, 0);
      expect(out.last, 1);
    });

    test('refuses an answer that never gets decisive', () {
      expect(
        normaliseModelOutput(Float32List.fromList([0.4, 0.5, 0.6])),
        isNull,
      );
    });
  });

  group('tidyMask', () {
    test('drops specks, keeps big regions, fills a small hole', () {
      const width = 40;
      const height = 20;
      final mask = Uint8List(width * height);
      void set(int x, int y) => mask[y * width + x] = 1;
      // A 15×15 garment with a one-pixel hole in it.
      for (var y = 2; y < 17; y++) {
        for (var x = 2; x < 17; x++) {
          if (!(x == 9 && y == 9)) set(x, y);
        }
      }
      // A second, 5×5: more than a tenth of the first, so a garment too.
      for (var y = 5; y < 10; y++) {
        for (var x = 25; x < 30; x++) {
          set(x, y);
        }
      }
      // A speck.
      set(36, 17);

      final tidy = tidyMask(mask, width, height)!;
      expect(tidy[9 * width + 9], 1, reason: 'the hole is filled');
      expect(tidy[7 * width + 27], 1, reason: 'the second region stays');
      expect(tidy[17 * width + 36], 0, reason: 'the speck goes');
      expect(tidy.where((v) => v == 1).length, 225 + 25);
    });

    test('leaves a hole too big to be a button', () {
      const width = 20;
      const height = 20;
      final mask = Uint8List(width * height);
      for (var y = 2; y < 18; y++) {
        for (var x = 2; x < 18; x++) {
          final inHole = x >= 8 && x < 12 && y >= 8 && y < 12;
          if (!inHole) mask[y * width + x] = 1;
        }
      }
      final tidy = tidyMask(mask, width, height)!;
      // Sixteen pixels of 240 is more than 3%: a real gap, kept.
      expect(tidy[9 * width + 9], 0);
    });

    test('is null when there is nothing', () {
      expect(tidyMask(Uint8List(12), 4, 3), isNull);
    });
  });

  group('erode', () {
    test('takes a pixel off the outline, but not at the frame', () {
      final mask = maskOf(['#####', '#####', '#####', '#####']);
      expect(rowsOf(erode(mask, 5, 4, 1), 5), [
        '#####',
        '#####',
        '#####',
        '#####',
      ]);
      final inner = maskOf(['.....', '.###.', '.###.', '.###.', '.....']);
      expect(rowsOf(erode(inner, 5, 5, 1), 5), [
        '.....',
        '.....',
        '..#..',
        '.....',
        '.....',
      ]);
    });
  });

  group('renderCutout', () {
    // A dark square on a white board, its outermost ring blended pale, as a
    // camera records the edge of a dark shirt on white.
    const size = 24;
    Uint8List photo() {
      final rgba = Uint8List(size * size * 4);
      for (var y = 0; y < size; y++) {
        for (var x = 0; x < size; x++) {
          final i = (y * size + x) * 4;
          final inside = x >= 4 && x < 20 && y >= 4 && y < 20;
          final ring = inside && (x == 4 || x == 19 || y == 4 || y == 19);
          final v = !inside ? 240 : (ring ? 180 : 30);
          rgba[i] = v;
          rgba[i + 1] = v;
          rgba[i + 2] = v;
          rgba[i + 3] = 255;
        }
      }
      return rgba;
    }

    Uint8List square() => Uint8List.fromList([
      for (var y = 0; y < size; y++)
        for (var x = 0; x < size; x++)
          x >= 4 && x < 20 && y >= 4 && y < 20 ? 1 : 0,
    ]);

    test('leaves no pale fringe on the edge', () {
      final cut = renderCutout(photo(), square(), size, size);
      for (var i = 0; i < size * size; i++) {
        final alpha = cut.rgba[i * 4 + 3];
        if (alpha > 20) {
          expect(cut.rgba[i * 4], lessThan(80), reason: 'pixel $i');
        }
      }
    });

    test('is transparent away from the garment and opaque inside it', () {
      final cut = renderCutout(photo(), square(), size, size);
      expect(cut.rgba[3], 0);
      expect(cut.rgba[(12 * size + 12) * 4 + 3], 255);
      expect(cut.coverage, closeTo(256 / 576, 1e-9));
      expect(cut.isPlausible, isTrue);
    });
  });

  group('the rest', () {
    test('cutoutSize caps the longest edge and never upscales', () {
      expect(cutoutSize(3000, 4000), (576, 768));
      expect(cutoutSize(400, 300), (400, 300));
    });

    test('upscaleMask keeps a constant mask constant', () {
      final soft = Float32List(4 * 4)..fillRange(0, 16, 0.75);
      final big = upscaleMask(soft, 4, 10, 7);
      expect(big.every((v) => (v - 0.75).abs() < 1e-6), isTrue);
    });

    test('modelInput is channels first, normalised as u2netp expects', () {
      final rgba = Uint8List.fromList([255, 0, 128, 255]);
      final input = modelInput(rgba, 1);
      expect(input[0], closeTo((1 - 0.485) / 0.229, 1e-5));
      expect(input[1], closeTo((0 - 0.456) / 0.224, 1e-5));
      expect(input[2], closeTo((128 / 255 - 0.406) / 0.225, 1e-5));
    });

    test('refineCutout finds no subject in an indecisive answer', () {
      final rgba = Uint8List(8 * 8 * 4);
      expect(
        refineCutout(
          rgba: rgba,
          width: 8,
          height: 8,
          modelOutput: Float32List(4 * 4)..fillRange(0, 16, 0.5),
          side: 4,
        ),
        isNull,
      );
    });
  });
}
