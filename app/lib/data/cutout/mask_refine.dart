/// From a segmentation model's soft mask to a finished cutout, in plain Dart.
///
/// The same steps the server takes after its model has answered
/// (`server/app/services/images/learned.py` and `cutout.py`), so a cutout made
/// on the phone looks like one made on the server:
///
/// 1. **Refine** the model's blurry 320×320 answer against the photograph with
///    a guided filter, so the outline follows the garment's real edges.
/// 2. **Tidy**: keep the regions that matter (any at least a tenth the size of
///    the biggest, so a pair of socks stays two socks), drop specks, and fill
///    small holes (a button the model saw through).
/// 3. **Off the board** (`board.dart`): look again at only what was found, and
///    drop any patch of background left inside it.
/// 4. **Render**: erode the outline a pixel, rebuild the edge band's colour
///    from the garment's interior so no pale fringe survives on a dark tile,
///    and feather the alpha lightly.
///
/// Everything works on flat typed lists, row by row, at the size the cutout is
/// returned at (at most 768 on its longest edge), which on a phone is a few
/// tens of milliseconds per step. Nothing here touches a browser; the bridge
/// that decodes, runs the model and encodes the PNG is
/// `on_device_cutout_web.dart`.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import 'board.dart';

/// Guided-filter window as a fraction of the longer edge, and its regulariser.
const double _guideRadiusFraction = 0.012;
const double _guideEps = 2e-3;

/// Regions smaller than this fraction of the largest are specks.
const double _keepRegionFraction = 0.10;

/// Holes up to this fraction of the subject are filled.
const double _fillHoleFraction = 0.03;

/// How far inside the garment its colour is trusted, and how far out that
/// colour is spread over the edge band.
const int _edgeTrustPx = 3;
const int _edgeFillRadius = 8;

/// A result outside this share of the frame is not a garment separated from
/// its background: it is the whole photograph, or a scrap of one. The server's
/// `Cutout.is_plausible` uses the same range.
const double minPlausibleCoverage = 0.04;
const double maxPlausibleCoverage = 0.92;

/// A finished cutout, before it is encoded.
final class RefinedCutout {
  const RefinedCutout({
    required this.rgba,
    required this.width,
    required this.height,
    required this.coverage,
  });

  /// Premultiplied-free RGBA, row by row.
  final Uint8List rgba;
  final int width;
  final int height;

  /// The share of the frame the garment covers, 0..1.
  final double coverage;

  bool get isPlausible =>
      coverage >= minPlausibleCoverage && coverage <= maxPlausibleCoverage;
}

/// The soft mask scaled from the model's square to [width]×[height], by
/// bilinear interpolation, clamped to 0..1.
Float32List upscaleMask(Float32List soft, int side, int width, int height) {
  final out = Float32List(width * height);
  final sx = side / width;
  final sy = side / height;
  for (var y = 0; y < height; y++) {
    final fy = ((y + 0.5) * sy - 0.5).clamp(0.0, side - 1.0);
    final y0 = fy.floor();
    final y1 = math.min(y0 + 1, side - 1);
    final wy = fy - y0;
    for (var x = 0; x < width; x++) {
      final fx = ((x + 0.5) * sx - 0.5).clamp(0.0, side - 1.0);
      final x0 = fx.floor();
      final x1 = math.min(x0 + 1, side - 1);
      final wx = fx - x0;
      final top = soft[y0 * side + x0] * (1 - wx) + soft[y0 * side + x1] * wx;
      final bottom =
          soft[y1 * side + x0] * (1 - wx) + soft[y1 * side + x1] * wx;
      out[y * width + x] = (top * (1 - wy) + bottom * wy).clamp(0.0, 1.0);
    }
  }
  return out;
}

/// [raw] stretched to 0..1, or null when it never gets decisive: a model that
/// finds nothing salient still answers, and stretching that answer would turn
/// noise into a subject.
Float32List? normaliseModelOutput(Float32List raw, {double minRange = 0.35}) {
  var low = double.infinity;
  var high = double.negativeInfinity;
  for (final v in raw) {
    if (v < low) low = v;
    if (v > high) high = v;
  }
  if (!(high - low >= minRange)) return null;
  final span = high - low;
  return Float32List.fromList([for (final v in raw) (v - low) / span]);
}

/// The mean over a (2r+1) square window at every pixel, by integral image.
/// Windows are clipped at the frame, so an edge pixel is the mean of the
/// pixels that exist.
Float32List boxMean(Float32List values, int width, int height, int radius) {
  final stride = width + 1;
  final integral = Float64List(stride * (height + 1));
  for (var y = 0; y < height; y++) {
    var row = 0.0;
    for (var x = 0; x < width; x++) {
      row += values[y * width + x];
      integral[(y + 1) * stride + x + 1] = integral[y * stride + x + 1] + row;
    }
  }
  final out = Float32List(width * height);
  for (var y = 0; y < height; y++) {
    final y0 = math.max(0, y - radius);
    final y1 = math.min(height, y + radius + 1);
    for (var x = 0; x < width; x++) {
      final x0 = math.max(0, x - radius);
      final x1 = math.min(width, x + radius + 1);
      final total =
          integral[y1 * stride + x1] -
          integral[y0 * stride + x1] -
          integral[y1 * stride + x0] +
          integral[y0 * stride + x0];
      out[y * width + x] = total / ((y1 - y0) * (x1 - x0));
    }
  }
  return out;
}

/// The brightness of [rgba], 0..1, by the same weights Pillow's `L` uses.
Float32List luminance(Uint8List rgba, int width, int height) {
  final out = Float32List(width * height);
  for (var i = 0; i < width * height; i++) {
    out[i] =
        (rgba[i * 4] * 299 + rgba[i * 4 + 1] * 587 + rgba[i * 4 + 2] * 114) /
        255000.0;
  }
  return out;
}

/// The soft mask pulled onto the photograph's own edges (He et al.'s guided
/// filter, the photograph's brightness as the guide), thresholded at a half.
Uint8List guidedMask(
  Float32List guide,
  Float32List soft,
  int width,
  int height,
) {
  final radius = math.max(
    2,
    (math.max(width, height) * _guideRadiusFraction).round(),
  );
  final n = width * height;
  final gs = Float32List(n);
  final gg = Float32List(n);
  for (var i = 0; i < n; i++) {
    gs[i] = guide[i] * soft[i];
    gg[i] = guide[i] * guide[i];
  }
  final meanG = boxMean(guide, width, height, radius);
  final meanS = boxMean(soft, width, height, radius);
  final meanGS = boxMean(gs, width, height, radius);
  final meanGG = boxMean(gg, width, height, radius);

  final slope = Float32List(n);
  final offset = Float32List(n);
  for (var i = 0; i < n; i++) {
    final covariance = meanGS[i] - meanG[i] * meanS[i];
    final variance = meanGG[i] - meanG[i] * meanG[i];
    slope[i] = covariance / (variance + _guideEps);
    offset[i] = meanS[i] - slope[i] * meanG[i];
  }
  final meanSlope = boxMean(slope, width, height, radius);
  final meanOffset = boxMean(offset, width, height, radius);

  final mask = Uint8List(n);
  for (var i = 0; i < n; i++) {
    mask[i] = meanSlope[i] * guide[i] + meanOffset[i] >= 0.5 ? 1 : 0;
  }
  return mask;
}

/// Four-connected regions of the pixels in [mask] equal to [value]: a label
/// per pixel (0 for none) and each label's size, label 1 first.
(Int32List, List<int>) labelRegions(
  Uint8List mask,
  int width,
  int height, {
  int value = 1,
}) {
  final labels = Int32List(width * height);
  final sizes = <int>[0];
  final stack = <int>[];
  for (var start = 0; start < width * height; start++) {
    if (mask[start] != value || labels[start] != 0) continue;
    final label = sizes.length;
    var size = 0;
    labels[start] = label;
    stack.add(start);
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      size++;
      final x = i % width;
      final y = i ~/ width;
      void visit(int j) {
        if (mask[j] == value && labels[j] == 0) {
          labels[j] = label;
          stack.add(j);
        }
      }

      if (x > 0) visit(i - 1);
      if (x < width - 1) visit(i + 1);
      if (y > 0) visit(i - width);
      if (y < height - 1) visit(i + width);
    }
    sizes.add(size);
  }
  return (labels, sizes);
}

/// [mask] with specks dropped and small holes filled, or null when there is
/// no subject at all.
Uint8List? tidyMask(Uint8List mask, int width, int height) {
  final (labels, sizes) = labelRegions(mask, width, height);
  if (sizes.length <= 1) return null;
  final biggest = sizes.skip(1).reduce(math.max);
  final keep = Uint8List(width * height);
  var subject = 0;
  for (var i = 0; i < keep.length; i++) {
    final label = labels[i];
    if (label != 0 && sizes[label] >= biggest * _keepRegionFraction) {
      keep[i] = 1;
      subject++;
    }
  }

  final (holes, holeSizes) = labelRegions(keep, width, height, value: 0);
  final touches = List<bool>.filled(holeSizes.length, false);
  for (var x = 0; x < width; x++) {
    touches[holes[x]] = true;
    touches[holes[(height - 1) * width + x]] = true;
  }
  for (var y = 0; y < height; y++) {
    touches[holes[y * width]] = true;
    touches[holes[y * width + width - 1]] = true;
  }
  for (var i = 0; i < keep.length; i++) {
    final label = holes[i];
    if (label != 0 &&
        !touches[label] &&
        holeSizes[label] <= subject * _fillHoleFraction) {
      keep[i] = 1;
    }
  }
  return keep;
}

/// [mask] eroded by [pixels]: a pixel stays only when its whole
/// (2·pixels+1) square is inside the mask, as Pillow's MinFilter does.
Uint8List erode(Uint8List mask, int width, int height, int pixels) {
  if (pixels <= 0) return Uint8List.fromList(mask);
  final asFloat = Float32List(width * height);
  for (var i = 0; i < mask.length; i++) {
    asFloat[i] = mask[i].toDouble();
  }
  // The window's mean is 1 only when every pixel in it is set. Windows are
  // clipped at the frame, so a garment touching the edge is not eaten there.
  final mean = boxMean(asFloat, width, height, pixels);
  return Uint8List.fromList([for (final m in mean) m > 0.9999 ? 1 : 0]);
}

/// The finished cutout of [rgba] through [mask], both [width]×[height].
RefinedCutout renderCutout(
  Uint8List rgba,
  Uint8List mask,
  int width,
  int height,
) {
  final n = width * height;
  var covered = 0;
  for (final m in mask) {
    covered += m;
  }

  final outline = erode(mask, width, height, 1);
  final interior = erode(mask, width, height, _edgeTrustPx);

  final weight = Float32List(n);
  for (var i = 0; i < n; i++) {
    weight[i] = interior[i].toDouble();
  }
  final support = boxMean(weight, width, height, _edgeFillRadius);
  final channels = [
    for (var c = 0; c < 3; c++)
      boxMean(
        Float32List.fromList([
          for (var i = 0; i < n; i++) rgba[i * 4 + c] * weight[i],
        ]),
        width,
        height,
        _edgeFillRadius,
      ),
  ];

  final out = Uint8List(n * 4);
  for (var i = 0; i < n; i++) {
    final reach = support[i] > 1e-3 && interior[i] == 0;
    for (var c = 0; c < 3; c++) {
      out[i * 4 + c] = reach
          ? (channels[c][i] / support[i]).round().clamp(0, 255)
          : rgba[i * 4 + c];
    }
  }

  // A light feather: a 3×3 binomial blur of the outline, close to the
  // server's one-pixel Gaussian.
  final alpha = Float32List(n);
  const kernel = [1.0, 2.0, 1.0];
  final across = Float32List(n);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var sum = 0.0;
      var total = 0.0;
      for (var k = -1; k <= 1; k++) {
        final xx = x + k;
        if (xx < 0 || xx >= width) continue;
        sum += outline[y * width + xx] * kernel[k + 1];
        total += kernel[k + 1];
      }
      across[y * width + x] = sum / total;
    }
  }
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var sum = 0.0;
      var total = 0.0;
      for (var k = -1; k <= 1; k++) {
        final yy = y + k;
        if (yy < 0 || yy >= height) continue;
        sum += across[yy * width + x] * kernel[k + 1];
        total += kernel[k + 1];
      }
      alpha[y * width + x] = sum / total;
    }
  }
  for (var i = 0; i < n; i++) {
    final a = (alpha[i] * 255).round().clamp(0, 255);
    out[i * 4 + 3] = a;
    // A fully transparent pixel carries no colour, as the server's PNG
    // optimiser would leave it; it keeps the encoded file small.
    if (a == 0) {
      out[i * 4] = 0;
      out[i * 4 + 1] = 0;
      out[i * 4 + 2] = 0;
    }
  }

  return RefinedCutout(
    rgba: out,
    width: width,
    height: height,
    coverage: n == 0 ? 0 : covered / n,
  );
}

/// Asks the model about a photograph: its [modelInput] in, its raw answer out.
typedef Infer = Future<Float32List> Function(Float32List input);

/// The finished cutout of the photograph [rgba], given its picture at the
/// model's size in [small], or null when there is no subject to cut out.
///
/// Usually asks the model twice: once about the photograph and once about the
/// part of it the first answer covers (see `board.dart`).
Future<RefinedCutout?> cutOut({
  required Uint8List rgba,
  required int width,
  required int height,
  required Uint8List small,
  required Infer infer,
  int side = 320,
}) async {
  var mask = subjectMask(
    rgba: rgba,
    width: width,
    height: height,
    modelOutput: await infer(modelInput(small, side)),
    side: side,
  );
  if (mask == null) return null;

  if (secondLookBox(mask, width, height) case final box?) {
    final across = box.right - box.left, down = box.bottom - box.top;
    final closer = cropRgba(rgba, width, box);
    final found = subjectMask(
      rgba: closer,
      width: across,
      height: down,
      modelOutput: await infer(
        modelInput(resizeRgba(closer, across, down, side, side), side),
      ),
      side: side,
    );
    if (found != null) {
      final second = placeSecondLook(mask, found, box, width);
      if (acceptSecondLook(rgba, mask, second, width, height)) mask = second;
    }
  }
  return renderCutout(
    rgba,
    withoutGaps(rgba, mask, width, height),
    width,
    height,
  );
}

/// The garment in the photograph [rgba] by the model's raw 320×320 answer
/// about it, or null when there is no subject.
Uint8List? subjectMask({
  required Uint8List rgba,
  required int width,
  required int height,
  required Float32List modelOutput,
  int side = 320,
}) {
  final normalised = normaliseModelOutput(modelOutput);
  if (normalised == null) return null;
  final soft = upscaleMask(normalised, side, width, height);
  final mask = guidedMask(luminance(rgba, width, height), soft, width, height);
  return tidyMask(mask, width, height);
}

/// The model's input: [rgba] at side×side, scaled to 0..1 and normalised by
/// the ImageNet mean and deviation u2netp was trained with, channels first.
Float32List modelInput(Uint8List rgba, int side) {
  const mean = [0.485, 0.456, 0.406];
  const std = [0.229, 0.224, 0.225];
  final plane = side * side;
  final out = Float32List(3 * plane);
  for (var i = 0; i < plane; i++) {
    for (var c = 0; c < 3; c++) {
      out[c * plane + i] = (rgba[i * 4 + c] / 255.0 - mean[c]) / std[c];
    }
  }
  return out;
}

/// The size a cutout is made at: [width]×[height] with its longest edge
/// capped at [maxEdge], never upscaled, neither edge rounded to zero.
(int, int) cutoutSize(int width, int height, {int maxEdge = 768}) {
  final longest = math.max(width, height);
  if (longest <= maxEdge) return (width, height);
  final scale = maxEdge / longest;
  return (
    math.max(1, (width * scale).round()),
    math.max(1, (height * scale).round()),
  );
}
