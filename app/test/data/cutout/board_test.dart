/// Board left in a cutout, and white clothes that must not be taken for it.
///
/// The scenes are drawn rather than photographed: black trousers with folds on
/// a white board lit from one side, the case that put a white wedge between the
/// legs of a real pair. `server/tests/test_board.py` asks the server's copy of
/// these steps the same questions.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:washing_advice/data/cutout/board.dart';
import 'package:washing_advice/data/cutout/mask_refine.dart';

const w = 200;
const h = 240;

typedef Where = bool Function(int x, int y);

/// Trousers from (50, 20) to (150, 220), split below the crotch at y = 100.
bool inLegGap(int x, int y) =>
    y >= 100 && y < 220 && (x - 100).abs() <= (y - 100) / 6;
bool inTrousers(int x, int y) =>
    x >= 50 && x < 150 && y >= 20 && y < 220 && !inLegGap(x, y);

Uint8List maskOf(Where where) => Uint8List.fromList([
  for (var y = 0; y < h; y++)
    for (var x = 0; x < w; x++) where(x, y) ? 1 : 0,
]);

/// A white board, brighter to the left, with [garment] painted on it.
/// [garment] answers a brightness, or null for board.
Uint8List photo(double? Function(int x, int y) garment, {Where? carpet}) {
  final random = math.Random(1);
  final out = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final value = carpet != null && carpet(x, y)
          ? 110 + random.nextDouble() * 50
          : garment(x, y) ?? 244 - 20 * x / w + random.nextDouble() * 3;
      final i = (y * w + x) * 4;
      out[i] = out[i + 1] = out[i + 2] = value.round().clamp(0, 255);
      out[i + 3] = 255;
    }
  }
  return out;
}

/// Cloth of [brightness], with folds that vary it by about [depth].
double cloth(int x, int y, double brightness, {double depth = 0.08}) =>
    brightness * (1 + depth * math.sin(x / 5 + y / 9) * math.sin(y / 7));

int count(Uint8List mask, Where where) {
  var n = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      if (where(x, y)) n += mask[y * w + x];
    }
  }
  return n;
}

void main() {
  group('withoutGaps', () {
    test('takes the board out from between two legs', () {
      final rgba = photo((x, y) => inTrousers(x, y) ? cloth(x, y, 40) : null);
      final both = maskOf((x, y) => inTrousers(x, y) || inLegGap(x, y));

      final out = withoutGaps(rgba, both, w, h);

      final gap = count(both, inLegGap);
      expect(count(out, inLegGap), lessThan(gap * 0.02));
      expect(count(out, inTrousers), count(both, inTrousers));
    });

    test('takes it out when the photograph ends at the hem', () {
      final rgba = photo((x, y) => inTrousers(x, y) ? cloth(x, y, 40) : null);
      final both = maskOf((x, y) => inTrousers(x, y) || inLegGap(x, y));
      const box = (left: 40, top: 10, right: 160, bottom: 220);
      final out = withoutGaps(
        cropRgba(rgba, w, box),
        Uint8List.fromList([
          for (var y = box.top; y < box.bottom; y++)
            for (var x = box.left; x < box.right; x++) both[y * w + x],
        ]),
        120,
        210,
      );
      // The middle of the gap, just above the hem.
      expect(out[200 * 120 + 60], 0);
      expect(out[200 * 120 + 20], 1);
    });

    /// A dark tee of which [white] is white cloth, on the white board.
    void keeps(String what, Where white, {double depth = 0.05}) {
      test('keeps $what', () {
        bool tee(int x, int y) => x >= 40 && x < 160 && y >= 40 && y < 200;
        final rgba = photo(
          (x, y) => !tee(x, y)
              ? null
              : white(x, y)
              ? cloth(x, y, 232, depth: depth)
              : cloth(x, y, 50),
        );
        final mask = maskOf(tee);
        expect(withoutGaps(rgba, mask, w, h), mask);
      });
    }

    keeps('a white sleeve', (x, y) => x < 70 && y < 90);
    keeps('a white panel open at the hem', (x, y) => x > 85 && x < 115);
    // Flat as board, both of them, and saved by where they are.
    keeps('a white print', (x, y) {
      return x > 80 && x < 120 && y > 90 && y < 120;
    }, depth: 0);
    keeps('a thin white stripe', (x, y) => x > 98 && x < 102, depth: 0);

    test('leaves a white garment on a white board alone', () {
      bool tee(int x, int y) => x >= 40 && x < 160 && y >= 40 && y < 200;
      final rgba = photo((x, y) => tee(x, y) ? cloth(x, y, 230) : null);
      final mask = maskOf(tee);
      expect(withoutGaps(rgba, mask, w, h), mask);
    });
  });

  group('a second look', () {
    bool onBoard(int x, int y) => x >= 20 && x < 180 && y >= 10 && y < 230;
    final trousers = maskOf(inTrousers);
    final board = maskOf(onBoard);

    Uint8List scene() => photo(
      (x, y) => inTrousers(x, y) ? cloth(x, y, 40) : null,
      carpet: (x, y) => !onBoard(x, y),
    );

    test('covers what was found, and is not taken of the whole frame', () {
      expect(secondLookBox(board, w, h), (
        left: 20,
        top: 10,
        right: 180,
        bottom: 230,
      ));
      expect(secondLookBox(maskOf((_, _) => true), w, h), isNull);
      expect(secondLookBox(maskOf((_, _) => false), w, h), isNull);
    });

    test('is believed when what it drops is board', () {
      expect(acceptSecondLook(scene(), board, trousers, w, h), isTrue);
    });

    test('is not believed when what it drops is cloth', () {
      final rgba = photo(
        (x, y) => inTrousers(x, y) ? cloth(x, y, 40) : cloth(x, y, 225),
        carpet: (x, y) => !onBoard(x, y),
      );
      expect(acceptSecondLook(rgba, board, trousers, w, h), isFalse);
    });

    test('is not believed when it leaves only a print', () {
      final print = maskOf((x, y) => x > 80 && x < 120 && y > 90 && y < 130);
      expect(acceptSecondLook(scene(), board, print, w, h), isFalse);
    });

    test('cutOut asks again about the board and returns the garment', () async {
      const side = 80;
      Float32List answer(Where where, PixelBox box) => Float32List.fromList([
        for (var y = 0; y < side; y++)
          for (var x = 0; x < side; x++)
            where(
                  box.left + (x + 0.5) * (box.right - box.left) ~/ side,
                  box.top + (y + 0.5) * (box.bottom - box.top) ~/ side,
                )
                ? 1
                : 0,
      ]);
      final rgba = scene();
      var asked = 0;

      final cutout = await cutOut(
        rgba: rgba,
        width: w,
        height: h,
        small: resizeRgba(rgba, w, h, side, side),
        side: side,
        infer: (input) async {
          expect(input, hasLength(3 * side * side));
          return ++asked == 1
              ? answer(onBoard, (left: 0, top: 0, right: w, bottom: h))
              // Even the second look keeps the piece between the legs.
              : answer((x, y) => inTrousers(x, y) || inLegGap(x, y), (
                  left: 20,
                  top: 10,
                  right: 180,
                  bottom: 230,
                ));
        },
      );

      expect(asked, 2);
      int alpha(int x, int y) => cutout!.rgba[(y * w + x) * 4 + 3];
      expect(alpha(70, 150), 255, reason: 'a leg');
      expect(alpha(130, 150), 255, reason: 'the other');
      expect(alpha(30, 100), 0, reason: 'the board beside them');
      expect(alpha(100, 190), 0, reason: 'the board between them');
    });
  });
}
