/// Taking the board out of a cutout that still has some of it, in plain Dart.
///
/// A garment laid on a white board that does not fill the photograph defeats
/// the model in one particular way: what stands out from the carpet is the
/// *board*, so the board comes back as part of the subject, all of it or the
/// piece that shows between two trouser legs. Two steps put that right:
///
/// 1. A **second look** ([secondLookBox], [acceptSecondLook]): the model is
///    asked again about only what it found. Now the board fills the frame and
///    is the background. The answer is used only when what it takes away looks
///    like board, because a second look at a garment that fills its own frame
///    can lose part of it.
/// 2. **Gaps** ([withoutGaps]): a patch inside the subject in the colour of the
///    background around it, open to that background, mostly walled in by
///    garment and as flat as a board is, is the space between two legs.
///
/// Both lean on one measurement. A board or a wall, once its lighting is taken
/// out, varies by well under 1% of its brightness; cloth, however plain, has
/// folds, and varied by 2.5% or more in everything this was tried on. So a
/// white collar lining, a white sleeve or a white print on a white board is
/// kept, because it is not flat enough to be board.
///
/// The same steps, at the same sizes, are in
/// `server/app/services/images/board.py`.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'mask_refine.dart' show labelRegions;

/// The analysis runs on a copy this size: which patches are board is a coarse
/// question.
const int _edge = 192;

/// The most a surface may vary, as a share of its brightness, and be board.
const double _flat = 0.015;

/// How near a background colour, in RGB, a pixel must be to be taken for it,
/// on the small copy and at full size, where noise has not been averaged away.
const double _sameColour = 22;
const double _sameColourFull = 48;

/// A background colour has to be at least this share of the background.
const double _minColourShare = 0.01;

/// A gap is at least, and at most, this share of the subject.
const double _minGap = 0.004;
const double _maxGap = 0.35;

/// How much of a gap's outline may be open. A leg gap is open at the hem only;
/// a white sleeve or panel is open along most of its length.
const double _maxOpen = 0.40;

/// A second look has to leave this much of the first, or it has found a print
/// on a garment and not a garment on a board; and has to take away at least
/// [_minTaken] to be worth the change.
const double _minKept = 0.30;
const double _minTaken = 0.02;

/// Part of a photograph, in pixels; [right] and [bottom] are just past it.
typedef PixelBox = ({int left, int top, int right, int bottom});

/// The part of the frame [mask] covers, or null when a look at it alone would
/// be the same look again.
PixelBox? secondLookBox(Uint8List mask, int width, int height) {
  var left = width, top = height, right = 0, bottom = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (mask[y * width + x] == 0) continue;
      left = math.min(left, x);
      right = math.max(right, x + 1);
      top = math.min(top, y);
      bottom = math.max(bottom, y + 1);
    }
  }
  if (right - left < 32 || bottom - top < 32) return null;
  if ((right - left) * (bottom - top) >= 0.95 * width * height) return null;
  return (left: left, top: top, right: right, bottom: bottom);
}

/// The pixels of [rgba] inside [box].
Uint8List cropRgba(Uint8List rgba, int width, PixelBox box) {
  final across = box.right - box.left;
  final out = Uint8List(across * (box.bottom - box.top) * 4);
  for (var y = box.top; y < box.bottom; y++) {
    final from = (y * width + box.left) * 4;
    out.setRange(
      (y - box.top) * across * 4,
      (y - box.top + 1) * across * 4,
      rgba,
      from,
    );
  }
  return out;
}

/// [rgba] at [toWidth]×[toHeight], each pixel the mean of those it covers.
Uint8List resizeRgba(
  Uint8List rgba,
  int width,
  int height,
  int toWidth,
  int toHeight,
) {
  final out = Uint8List(toWidth * toHeight * 4);
  for (var y = 0; y < toHeight; y++) {
    final (y0, y1) = _span(y, toHeight, height);
    for (var x = 0; x < toWidth; x++) {
      final (x0, x1) = _span(x, toWidth, width);
      final n = (y1 - y0) * (x1 - x0);
      for (var c = 0; c < 4; c++) {
        var sum = 0;
        for (var yy = y0; yy < y1; yy++) {
          for (var xx = x0; xx < x1; xx++) {
            sum += rgba[(yy * width + xx) * 4 + c];
          }
        }
        out[(y * toWidth + x) * 4 + c] = (sum / n).round();
      }
    }
  }
  return out;
}

/// The source pixels that pixel [i] of [to] covers, out of [from].
(int, int) _span(int i, int to, int from) {
  final start = (i * from) ~/ to;
  final end = ((i + 1) * from + to - 1) ~/ to;
  return (start, math.max(start + 1, math.min(end, from)));
}

/// [found], the mask of what is inside [box], back in the whole frame and kept
/// to what [first] already had.
Uint8List placeSecondLook(
  Uint8List first,
  Uint8List found,
  PixelBox box,
  int width,
) {
  final out = Uint8List(first.length);
  final across = box.right - box.left;
  for (var y = box.top; y < box.bottom; y++) {
    for (var x = box.left; x < box.right; x++) {
      final i = y * width + x;
      out[i] = first[i] & found[(y - box.top) * across + x - box.left];
    }
  }
  return out;
}

/// Whether what [second] drops from [first] is board.
bool acceptSecondLook(
  Uint8List rgba,
  Uint8List first,
  Uint8List second,
  int width,
  int height,
) {
  final small = _Small.of(rgba, width, height);
  final before = small.shrink(first, width, height);
  final after = small.shrink(second, width, height);
  final taken = Uint8List(before.length);
  for (var i = 0; i < taken.length; i++) {
    taken[i] = before[i] & (1 - after[i]);
  }
  final subject = _count(before);
  final gone = _count(taken);
  if (gone < subject * _minTaken || _count(after) < subject * _minKept) {
    return false;
  }
  // Two cells in from either edge: the outline itself is never flat.
  final inside = small.erode(taken, 2);
  final area = _count(inside);
  if (area < gone * 0.25) return false;
  // Each piece by itself: a board is often lit differently either side.
  final (labels, sizes) = labelRegions(inside, small.width, small.height);
  var flat = 0;
  for (var label = 1; label < sizes.length; label++) {
    if (small.isFlat(_only(labels, label))) flat += sizes[label];
  }
  return flat >= 0.8 * area;
}

/// [mask] without the patches of background it closed in on.
Uint8List withoutGaps(Uint8List rgba, Uint8List mask, int width, int height) {
  final small = _Small.of(rgba, width, height);
  final subject = small.shrink(mask, width, height);
  final area = _count(subject);
  final outside = small.erode(
    Uint8List.fromList([for (final s in subject) 1 - s]),
    1,
  );
  if (area == 0 || _count(outside) < 20) return mask;
  final palette = small.palette(outside);
  if (palette.isEmpty) return mask;

  final match = Uint8List(subject.length);
  for (var i = 0; i < match.length; i++) {
    if (subject[i] == 1 &&
        _nearest(small.rgb, i * 3, palette) <= _sameColour * _sameColour) {
      match[i] = 1;
    }
  }
  final (labels, sizes) = labelRegions(match, small.width, small.height);
  final gaps = Uint8List(subject.length);
  final cores = Uint8List(subject.length);
  var any = false;
  for (var label = 1; label < sizes.length; label++) {
    final size = sizes[label];
    if (size < area * _minGap || size > area * _maxGap) continue;
    final patch = _only(labels, label);
    // Too thin to be a gap: a stripe, a seam, a sliver along the outline.
    final core = small.erode(patch, 2);
    if (_count(core) < size * 0.15) continue;
    final (opened, total) = small.outline(patch, subject);
    if (opened == 0 || opened > total * _maxOpen) continue;
    if (!small.isFlat(core)) continue;
    any = true;
    for (var i = 0; i < gaps.length; i++) {
      gaps[i] |= patch[i];
      cores[i] |= core[i];
    }
  }
  if (!any) return mask;
  // The colours of its middle: at its edge they are half garment.
  final colours = small.palette(cores);
  if (colours.isEmpty) return mask;

  // Back at full size: near a gap, whatever has the background's colour.
  final near = small.dilate(gaps, 2);
  final out = Uint8List.fromList(mask);
  for (var y = 0; y < height; y++) {
    final sy = (y * small.height) ~/ height;
    for (var x = 0; x < width; x++) {
      final i = y * width + x;
      if (mask[i] == 0) continue;
      if (near[sy * small.width + (x * small.width) ~/ width] == 0) continue;
      if (_nearest(rgba, i * 4, colours) <= _sameColourFull * _sameColourFull) {
        out[i] = 0;
      }
    }
  }
  return out;
}

int _count(Uint8List mask) {
  var n = 0;
  for (final m in mask) {
    n += m;
  }
  return n;
}

Uint8List _only(Int32List labels, int label) =>
    Uint8List.fromList([for (final l in labels) l == label ? 1 : 0]);

/// The squared distance from the pixel at [at] in [pixels] to the nearest of
/// [colours].
double _nearest(List<num> pixels, int at, List<(double, double, double)> of) {
  var best = double.infinity;
  for (final (r, g, b) in of) {
    final dr = pixels[at] - r, dg = pixels[at + 1] - g, db = pixels[at + 2] - b;
    best = math.min(best, dr * dr + dg * dg + db * db);
  }
  return best;
}

/// The photograph at the size the analysis runs at.
class _Small {
  _Small(this.rgb, this.width, this.height);

  factory _Small.of(Uint8List rgba, int width, int height) {
    final scale = math.min(1, _edge / math.max(width, height));
    final w = math.max(1, (width * scale).round());
    final h = math.max(1, (height * scale).round());
    final small = Float32List(w * h * 3);
    for (var y = 0; y < h; y++) {
      final (y0, y1) = _span(y, h, height);
      for (var x = 0; x < w; x++) {
        final (x0, x1) = _span(x, w, width);
        final n = (y1 - y0) * (x1 - x0);
        for (var c = 0; c < 3; c++) {
          var sum = 0;
          for (var yy = y0; yy < y1; yy++) {
            for (var xx = x0; xx < x1; xx++) {
              sum += rgba[(yy * width + xx) * 4 + c];
            }
          }
          small[(y * w + x) * 3 + c] = sum / n;
        }
      }
    }
    return _Small(small, w, h);
  }

  final Float32List rgb;
  final int width;
  final int height;

  /// [mask], [fromWidth]×[fromHeight], at this size: set where half of what a
  /// pixel covers is.
  Uint8List shrink(Uint8List mask, int fromWidth, int fromHeight) {
    final out = Uint8List(width * height);
    for (var y = 0; y < height; y++) {
      final (y0, y1) = _span(y, height, fromHeight);
      for (var x = 0; x < width; x++) {
        final (x0, x1) = _span(x, width, fromWidth);
        var sum = 0;
        for (var yy = y0; yy < y1; yy++) {
          for (var xx = x0; xx < x1; xx++) {
            sum += mask[yy * fromWidth + xx];
          }
        }
        out[y * width + x] = sum * 2 >= (y1 - y0) * (x1 - x0) ? 1 : 0;
      }
    }
    return out;
  }

  /// [mask] without its outermost pixels, [steps] times over. The frame does
  /// not count as an edge.
  Uint8List erode(Uint8List mask, int steps) {
    var from = mask;
    for (var step = 0; step < steps; step++) {
      final out = Uint8List(from.length);
      for (var y = 0; y < height; y++) {
        for (var x = 0; x < width; x++) {
          final i = y * width + x;
          if (from[i] == 1 &&
              (x == 0 || from[i - 1] == 1) &&
              (x == width - 1 || from[i + 1] == 1) &&
              (y == 0 || from[i - width] == 1) &&
              (y == height - 1 || from[i + width] == 1)) {
            out[i] = 1;
          }
        }
      }
      from = out;
    }
    return from;
  }

  Uint8List dilate(Uint8List mask, int steps) {
    final grown = erode(
      Uint8List.fromList([for (final m in mask) 1 - m]),
      steps,
    );
    return Uint8List.fromList([for (final g in grown) 1 - g]);
  }

  /// The colours the pixels in [mask] are made of: the mean of each 16-level
  /// cell that holds a real share of them.
  List<(double, double, double)> palette(Uint8List mask) {
    final cells = <int, List<double>>{};
    var n = 0;
    for (var i = 0; i < mask.length; i++) {
      if (mask[i] == 0) continue;
      n++;
      final r = rgb[i * 3], g = rgb[i * 3 + 1], b = rgb[i * 3 + 2];
      final cell = cells.putIfAbsent(
        (r ~/ 16) * 256 + (g ~/ 16) * 16 + b ~/ 16,
        () => [0, 0, 0, 0],
      );
      cell[0] += r;
      cell[1] += g;
      cell[2] += b;
      cell[3]++;
    }
    final least = math.max(3, n * _minColourShare);
    return [
      for (final [r, g, b, count] in cells.values)
        if (count >= least) (r / count, g / count, b / count),
    ];
  }

  /// How many of [patch]'s outer sides face the background or the frame, and
  /// how many sides it has.
  (int, int) outline(Uint8List patch, Uint8List subject) {
    var opened = 0;
    var total = 0;
    void side(bool inFrame, int j) {
      if (inFrame && patch[j] == 1) return;
      total++;
      if (!inFrame || subject[j] == 0) opened++;
    }

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final i = y * width + x;
        if (patch[i] == 0) continue;
        side(x > 0, i - 1);
        side(x < width - 1, i + 1);
        side(y > 0, i - width);
        side(y < height - 1, i + width);
      }
    }
    return (opened, total);
  }

  /// Whether [patch] is a smooth surface once its lighting is taken out.
  ///
  /// The lighting is a quadratic in x and y, fitted to the patch's brightness;
  /// a lamp to one side or a corner in shade is that, and a fold is not.
  bool isFlat(Uint8List patch) {
    final n = _count(patch);
    if (n < 12) return false;
    final normal = List.generate(6, (_) => Float64List(7));
    final terms = Float64List(6);
    void termsAt(int i) {
      final x = (i % width) / width - 0.5, y = (i ~/ width) / height - 0.5;
      terms
        ..[0] = 1
        ..[1] = x
        ..[2] = y
        ..[3] = x * x
        ..[4] = y * y
        ..[5] = x * y;
    }

    double brightness(int i) =>
        rgb[i * 3] * 0.299 + rgb[i * 3 + 1] * 0.587 + rgb[i * 3 + 2] * 0.114;

    var mean = 0.0;
    for (var i = 0; i < patch.length; i++) {
      if (patch[i] == 0) continue;
      termsAt(i);
      final value = brightness(i);
      mean += value / n;
      for (var r = 0; r < 6; r++) {
        for (var c = 0; c < 6; c++) {
          normal[r][c] += terms[r] * terms[c];
        }
        normal[r][6] += terms[r] * value;
      }
    }
    final fit = _solve(normal);
    var error = 0.0;
    var squared = 0.0;
    for (var i = 0; i < patch.length; i++) {
      if (patch[i] == 0) continue;
      termsAt(i);
      var left = brightness(i);
      for (var c = 0; c < 6; c++) {
        left -= terms[c] * fit[c];
      }
      error += left;
      squared += left * left;
    }
    final variance = squared / n - (error / n) * (error / n);
    return math.sqrt(math.max(0, variance)) <= _flat * math.max(mean, 1);
  }
}

/// The six unknowns of the symmetric system [rows] (its last column the right
/// hand side), by elimination, nudged so a patch one pixel wide still has an
/// answer.
Float64List _solve(List<Float64List> rows) {
  const n = 6;
  for (var i = 0; i < n; i++) {
    rows[i][i] += 1e-6;
  }
  for (var i = 0; i < n; i++) {
    var pivot = i;
    for (var r = i + 1; r < n; r++) {
      if (rows[r][i].abs() > rows[pivot][i].abs()) pivot = r;
    }
    final swap = rows[i];
    rows[i] = rows[pivot];
    rows[pivot] = swap;
    for (var r = i + 1; r < n; r++) {
      final by = rows[r][i] / rows[i][i];
      for (var c = i; c <= n; c++) {
        rows[r][c] -= by * rows[i][c];
      }
    }
  }
  final out = Float64List(n);
  for (var i = n - 1; i >= 0; i--) {
    var value = rows[i][n];
    for (var c = i + 1; c < n; c++) {
      value -= rows[i][c] * out[c];
    }
    out[i] = value / rows[i][i];
  }
  return out;
}
