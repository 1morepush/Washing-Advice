import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/widgets.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import 'svg_path.dart';

/// The five shapes on a care label, in the order it prints them.
enum CareSymbolGroup { wash, bleach, dry, iron, professional }

/// The care symbols there is art for.
enum CareSymbolKind {
  wash30(CareSymbolGroup.wash),
  wash30Mild(CareSymbolGroup.wash),
  wash30Gentle(CareSymbolGroup.wash),
  wash40(CareSymbolGroup.wash),
  wash40Mild(CareSymbolGroup.wash),
  wash40Gentle(CareSymbolGroup.wash),
  wash50(CareSymbolGroup.wash),
  wash50Mild(CareSymbolGroup.wash),
  wash50Gentle(CareSymbolGroup.wash),
  wash60(CareSymbolGroup.wash),
  wash60Mild(CareSymbolGroup.wash),
  wash60Gentle(CareSymbolGroup.wash),
  wash70(CareSymbolGroup.wash),
  wash70Mild(CareSymbolGroup.wash),
  wash70Gentle(CareSymbolGroup.wash),
  wash95(CareSymbolGroup.wash),
  wash95Mild(CareSymbolGroup.wash),
  wash95Gentle(CareSymbolGroup.wash),
  handWash(CareSymbolGroup.wash),
  doNotWash(CareSymbolGroup.wash),
  bleach(CareSymbolGroup.bleach),
  nonChlorineBleach(CareSymbolGroup.bleach),
  doNotBleach(CareSymbolGroup.bleach),
  doNotTumbleDry(CareSymbolGroup.dry),
  tumbleDryNoHeat(CareSymbolGroup.dry),
  tumbleDryLow(CareSymbolGroup.dry),
  tumbleDryMedium(CareSymbolGroup.dry),
  tumbleDryHigh(CareSymbolGroup.dry),
  dryFlat(CareSymbolGroup.dry),
  lineDry(CareSymbolGroup.dry),
  dripDry(CareSymbolGroup.dry),
  doNotIron(CareSymbolGroup.iron),
  ironLow(CareSymbolGroup.iron),
  ironMedium(CareSymbolGroup.iron),
  ironHigh(CareSymbolGroup.iron),
  dryCleanP(CareSymbolGroup.professional),
  dryCleanPGentle(CareSymbolGroup.professional),
  dryCleanF(CareSymbolGroup.professional),
  dryCleanFGentle(CareSymbolGroup.professional),
  wetClean(CareSymbolGroup.professional),
  wetCleanGentle(CareSymbolGroup.professional),
  doNotDryClean(CareSymbolGroup.professional);

  const CareSymbolKind(this.group);

  /// Which part of the label it belongs to.
  final CareSymbolGroup group;
}

/// A label printed inside a symbol, in grid units.
class CareText {
  const CareText(
    this.text, {
    required this.x,
    required this.y,
    this.size = 9.5,
  });

  final String text;

  /// Horizontal centre.
  final double x;

  /// Baseline.
  final double y;
  final double size;
}

/// The drawing of one symbol on a [careViewBox] grid.
class CareArt {
  const CareArt({
    required this.label,
    this.strokes = const [],
    this.fills = const [],
    this.text,
  });

  /// Default accessibility label.
  final String label;

  /// Outlines, drawn as round-capped strokes.
  final List<String> strokes;

  /// Solid shapes (the dots).
  final List<String> fills;

  final CareText? text;
}

/// Side of the square grid [careArt] is drawn on.
const double careViewBox = 40;

const double _strokeWidth = 2.1;

// Wash tub, then the wave on the water, which the numerals sit beneath.
const _tub = 'M5 10 L9.5 27 H30.5 L35 10';
const _water = 'M7 12.5 Q10.5 9.5 14 12.5 T21 12.5 T28 12.5 T34 12';
const _square = 'M6 6 H34 V34 H6 Z';
const _triangle = 'M20 6 L35 32 H5 Z';
const _circle = 'M7 20 A13 13 0 1 0 33 20 A13 13 0 1 0 7 20 Z';
const _iron = 'M4 30 L8.5 17.5 Q9.5 15 12.5 15 H30 Q34 15 34 19 V30 Z';
const _ironHandle = 'M14 15 Q14.5 9 20.5 9 H29';
// Hand wash: the water breaks where the hand goes in.
const _handWater = 'M7 12.5 Q8.5 11 10.5 11.3 M27 11.3 Q30.5 13.5 34 12';
const _hand =
    'M16.5 4 V11 L12.8 14.3 Q11.4 16.4 13.4 17.4 L16.5 16.4 V20 '
    'Q16.5 23.3 20 23.3 Q23.5 23.3 23.5 20 V4';
const _drum = 'M10.5 20 A9.5 9.5 0 1 0 29.5 20 A9.5 9.5 0 1 0 10.5 20 Z';

/// The art, hand-ported from the design proposal. Circles are written as two
/// arcs so that everything is path data.
const Map<CareSymbolKind, CareArt> careArt = {
  CareSymbolKind.wash30: CareArt(
    label: 'Wash at 30°',
    strokes: [_tub, _water],
    text: CareText('30', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash30Mild: CareArt(
    label: 'Wash at 30°, gentle',
    strokes: [_tub, _water, 'M9 32.5 H31'],
    text: CareText('30', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash30Gentle: CareArt(
    label: 'Wash at 30°, very gentle',
    strokes: [_tub, _water, 'M9 31.5 H31 M9 35.5 H31'],
    text: CareText('30', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash40: CareArt(
    label: 'Wash at 40°',
    strokes: [_tub, _water],
    text: CareText('40', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash40Mild: CareArt(
    label: 'Wash at 40°, gentle',
    strokes: [_tub, _water, 'M9 32.5 H31'],
    text: CareText('40', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash40Gentle: CareArt(
    label: 'Wash at 40°, very gentle',
    strokes: [_tub, _water, 'M9 31.5 H31 M9 35.5 H31'],
    text: CareText('40', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash50: CareArt(
    label: 'Wash at 50°',
    strokes: [_tub, _water],
    text: CareText('50', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash50Mild: CareArt(
    label: 'Wash at 50°, gentle',
    strokes: [_tub, _water, 'M9 32.5 H31'],
    text: CareText('50', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash50Gentle: CareArt(
    label: 'Wash at 50°, very gentle',
    strokes: [_tub, _water, 'M9 31.5 H31 M9 35.5 H31'],
    text: CareText('50', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash60: CareArt(
    label: 'Wash at 60°',
    strokes: [_tub, _water],
    text: CareText('60', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash60Mild: CareArt(
    label: 'Wash at 60°, gentle',
    strokes: [_tub, _water, 'M9 32.5 H31'],
    text: CareText('60', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash60Gentle: CareArt(
    label: 'Wash at 60°, very gentle',
    strokes: [_tub, _water, 'M9 31.5 H31 M9 35.5 H31'],
    text: CareText('60', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash70: CareArt(
    label: 'Wash at 70°',
    strokes: [_tub, _water],
    text: CareText('70', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash70Mild: CareArt(
    label: 'Wash at 70°, gentle',
    strokes: [_tub, _water, 'M9 32.5 H31'],
    text: CareText('70', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash70Gentle: CareArt(
    label: 'Wash at 70°, very gentle',
    strokes: [_tub, _water, 'M9 31.5 H31 M9 35.5 H31'],
    text: CareText('70', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash95: CareArt(
    label: 'Wash at 95°',
    strokes: [_tub, _water],
    text: CareText('95', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash95Mild: CareArt(
    label: 'Wash at 95°, gentle',
    strokes: [_tub, _water, 'M9 32.5 H31'],
    text: CareText('95', x: 20, y: 24.5),
  ),
  CareSymbolKind.wash95Gentle: CareArt(
    label: 'Wash at 95°, very gentle',
    strokes: [_tub, _water, 'M9 31.5 H31 M9 35.5 H31'],
    text: CareText('95', x: 20, y: 24.5),
  ),
  CareSymbolKind.handWash: CareArt(
    label: 'Hand wash',
    strokes: [_tub, _handWater, _hand],
  ),
  CareSymbolKind.doNotWash: CareArt(
    label: 'Do not wash',
    strokes: [_tub, _water, 'M5 6 L35 32 M35 6 L5 32'],
  ),
  CareSymbolKind.bleach: CareArt(label: 'Any bleach', strokes: [_triangle]),
  CareSymbolKind.nonChlorineBleach: CareArt(
    label: 'Non-chlorine bleach only',
    strokes: [_triangle, 'M15 32 L25 14.7 M25 32 L30 23.3'],
  ),
  CareSymbolKind.doNotBleach: CareArt(
    label: 'Do not bleach',
    strokes: [_triangle, 'M9 9 L31 35 M31 9 L9 35'],
  ),
  CareSymbolKind.doNotTumbleDry: CareArt(
    label: 'Do not tumble dry',
    strokes: [_square, _drum, 'M6 6 L34 34 M34 6 L6 34'],
  ),
  CareSymbolKind.tumbleDryNoHeat: CareArt(
    label: 'Tumble dry, no heat',
    strokes: [_square, _drum],
  ),
  CareSymbolKind.tumbleDryLow: CareArt(
    label: 'Tumble dry, low heat',
    strokes: [_square, _drum],
    fills: ['M18.5 20 A1.5 1.5 0 1 0 21.5 20 A1.5 1.5 0 1 0 18.5 20 Z'],
  ),
  CareSymbolKind.tumbleDryMedium: CareArt(
    label: 'Tumble dry, medium heat',
    strokes: [_square, _drum],
    fills: [
      'M15.0 20 A1.5 1.5 0 1 0 18.0 20 A1.5 1.5 0 1 0 15.0 20 Z',
      'M22.0 20 A1.5 1.5 0 1 0 25.0 20 A1.5 1.5 0 1 0 22.0 20 Z',
    ],
  ),
  CareSymbolKind.tumbleDryHigh: CareArt(
    label: 'Tumble dry, high heat',
    strokes: [_square, _drum],
    fills: [
      'M12.5 20 A1.5 1.5 0 1 0 15.5 20 A1.5 1.5 0 1 0 12.5 20 Z',
      'M18.5 20 A1.5 1.5 0 1 0 21.5 20 A1.5 1.5 0 1 0 18.5 20 Z',
      'M24.5 20 A1.5 1.5 0 1 0 27.5 20 A1.5 1.5 0 1 0 24.5 20 Z',
    ],
  ),
  CareSymbolKind.dryFlat: CareArt(
    label: 'Dry flat',
    strokes: [_square, 'M11 20 H29'],
  ),
  CareSymbolKind.lineDry: CareArt(
    label: 'Line dry',
    strokes: [_square, 'M7 7 Q20 18 33 7'],
  ),
  CareSymbolKind.dripDry: CareArt(
    label: 'Drip dry',
    strokes: [_square, 'M13.5 13 V27 M20 13 V27 M26.5 13 V27'],
  ),
  CareSymbolKind.doNotIron: CareArt(
    label: 'Do not iron',
    strokes: [_iron, _ironHandle, 'M5 6 L35 34 M35 6 L5 34'],
  ),
  CareSymbolKind.ironLow: CareArt(
    label: 'Iron on low heat',
    strokes: [_iron, _ironHandle],
    fills: ['M18.1 23.5 A1.9 1.9 0 1 0 21.9 23.5 A1.9 1.9 0 1 0 18.1 23.5 Z'],
  ),
  CareSymbolKind.ironMedium: CareArt(
    label: 'Iron on medium heat',
    strokes: [_iron, _ironHandle],
    fills: [
      'M14.6 23.5 A1.9 1.9 0 1 0 18.4 23.5 A1.9 1.9 0 1 0 14.6 23.5 Z',
      'M22.6 23.5 A1.9 1.9 0 1 0 26.4 23.5 A1.9 1.9 0 1 0 22.6 23.5 Z',
    ],
  ),
  CareSymbolKind.ironHigh: CareArt(
    label: 'Iron on high heat',
    strokes: [_iron, _ironHandle],
    fills: [
      'M12.1 23.5 A1.9 1.9 0 1 0 15.9 23.5 A1.9 1.9 0 1 0 12.1 23.5 Z',
      'M18.6 23.5 A1.9 1.9 0 1 0 22.4 23.5 A1.9 1.9 0 1 0 18.6 23.5 Z',
      'M25.1 23.5 A1.9 1.9 0 1 0 28.9 23.5 A1.9 1.9 0 1 0 25.1 23.5 Z',
    ],
  ),
  CareSymbolKind.dryCleanP: CareArt(
    label: 'Dry clean',
    strokes: [_circle],
    text: CareText('P', x: 20, y: 24.6, size: 13),
  ),
  CareSymbolKind.dryCleanPGentle: CareArt(
    label: 'Dry clean, gentle',
    strokes: [_circle, 'M9 37 H31'],
    text: CareText('P', x: 20, y: 24.6, size: 13),
  ),
  CareSymbolKind.dryCleanF: CareArt(
    label: 'Dry clean, petroleum solvent only',
    strokes: [_circle],
    text: CareText('F', x: 20, y: 24.6, size: 13),
  ),
  CareSymbolKind.dryCleanFGentle: CareArt(
    label: 'Dry clean, petroleum solvent only, gentle',
    strokes: [_circle, 'M9 37 H31'],
    text: CareText('F', x: 20, y: 24.6, size: 13),
  ),
  CareSymbolKind.wetClean: CareArt(
    label: 'Professional wet clean',
    strokes: [_circle],
    text: CareText('W', x: 20, y: 24.6, size: 13),
  ),
  CareSymbolKind.wetCleanGentle: CareArt(
    label: 'Professional wet clean, gentle',
    strokes: [_circle, 'M9 37 H31'],
    text: CareText('W', x: 20, y: 24.6, size: 13),
  ),
  CareSymbolKind.doNotDryClean: CareArt(
    label: 'Do not dry clean',
    strokes: [_circle, 'M6 6 L34 34 M34 6 L6 34'],
  ),
};

/// The symbols that apply to [care], in the order a label prints them: wash,
/// bleach, dry, iron, professional.
///
/// A symbol is shown only when it states no more than the label allows:
/// never a hotter tub, more dryer or iron heat, or a rougher cycle than was
/// printed. When no symbol is that exact, none is shown, and the label's own
/// words carry it. That leaves out:
///
/// * a machine wash below 30°, or with no temperature: every tub has a number;
/// * a bare circle, for a label that allows dry cleaning and names no solvent.
///
/// So **a row of symbols may still be partial.** It is an aid beside the words,
/// never a replacement for them.
///
/// Hand wash carries no number. The symbol means 40° at most, and a label that
/// asks for less says so in the words.
List<CareSymbolKind> careSymbolsFor(CareInstructions care) => [
  ?_washSymbol(care.wash),
  switch (care.bleach) {
    BleachAllowance.any => CareSymbolKind.bleach,
    BleachAllowance.nonChlorineOnly => CareSymbolKind.nonChlorineBleach,
    BleachAllowance.none => CareSymbolKind.doNotBleach,
  },
  if (!care.dry.tumbleDryAllowed)
    CareSymbolKind.doNotTumbleDry
  else
    // One dot per heat step, none at all for "no heat".
    switch (care.dry.tumbleDryHeat) {
      TumbleDryHeat.noHeat => CareSymbolKind.tumbleDryNoHeat,
      TumbleDryHeat.low => CareSymbolKind.tumbleDryLow,
      TumbleDryHeat.medium => CareSymbolKind.tumbleDryMedium,
      TumbleDryHeat.high => CareSymbolKind.tumbleDryHigh,
    },
  ?switch (care.dry.naturalDry) {
    NaturalDryMethod.flatDry => CareSymbolKind.dryFlat,
    NaturalDryMethod.lineDry => CareSymbolKind.lineDry,
    NaturalDryMethod.dripDry => CareSymbolKind.dripDry,
    null => null,
  },
  switch (care.iron.temperature) {
    IronTemperature.none => CareSymbolKind.doNotIron,
    IronTemperature.low => CareSymbolKind.ironLow,
    IronTemperature.medium => CareSymbolKind.ironMedium,
    IronTemperature.high => CareSymbolKind.ironHigh,
  },
  ..._professionalSymbols(care.professional),
];

CareSymbolKind? _washSymbol(WashCare wash) {
  switch (wash.method) {
    case WashMethod.hand:
      return CareSymbolKind.handWash;
    case WashMethod.doNotWash:
      return CareSymbolKind.doNotWash;
    case WashMethod.machine:
      break;
  }

  final max = wash.maxTempC;
  if (max == null) return null;
  // Hottest first, so the first tub the label allows is the closest: 35° gets
  // the 30° tub, never the 40° one, and 20° gets none.
  for (final (temp, normal, mild, gentle) in _tubs) {
    if (temp > max) continue;
    return switch (wash.agitation) {
      Agitation.normal => normal,
      Agitation.mild => mild,
      Agitation.veryMild => gentle,
    };
  }
  return null;
}

const _tubs = [
  (
    95,
    CareSymbolKind.wash95,
    CareSymbolKind.wash95Mild,
    CareSymbolKind.wash95Gentle,
  ),
  (
    70,
    CareSymbolKind.wash70,
    CareSymbolKind.wash70Mild,
    CareSymbolKind.wash70Gentle,
  ),
  (
    60,
    CareSymbolKind.wash60,
    CareSymbolKind.wash60Mild,
    CareSymbolKind.wash60Gentle,
  ),
  (
    50,
    CareSymbolKind.wash50,
    CareSymbolKind.wash50Mild,
    CareSymbolKind.wash50Gentle,
  ),
  (
    40,
    CareSymbolKind.wash40,
    CareSymbolKind.wash40Mild,
    CareSymbolKind.wash40Gentle,
  ),
  (
    30,
    CareSymbolKind.wash30,
    CareSymbolKind.wash30Mild,
    CareSymbolKind.wash30Gentle,
  ),
];

Iterable<CareSymbolKind> _professionalSymbols(ProfessionalCare care) sync* {
  if (care.doNotDryClean) yield CareSymbolKind.doNotDryClean;
  switch (care.solvent) {
    // Wet cleaning uses water, so a label can forbid dry cleaning and still
    // allow this.
    case CleaningSolvent.wetClean:
      yield care.gentleCycle
          ? CareSymbolKind.wetCleanGentle
          : CareSymbolKind.wetClean;
    case CleaningSolvent.perchloroethylene when !care.doNotDryClean:
      yield care.gentleCycle
          ? CareSymbolKind.dryCleanPGentle
          : CareSymbolKind.dryCleanP;
    case CleaningSolvent.hydrocarbon when !care.doNotDryClean:
      yield care.gentleCycle
          ? CareSymbolKind.dryCleanFGentle
          : CareSymbolKind.dryCleanF;
    case CleaningSolvent.perchloroethylene:
    case CleaningSolvent.hydrocarbon:
    case null:
      break;
  }
}

/// [careSymbolsFor] for a whole profile.
List<CareSymbolKind> careSymbolsForProfile(CareProfile profile) =>
    careSymbolsFor(profile.instructions);

/// A laundry care symbol drawn in a single [color].
///
/// The numerals use the ambient font ([DefaultTextStyle]) in bold unless
/// [fontFamily] is given. Announced as [semanticLabel], or a default derived
/// from [kind] ("Do not bleach"); pass an empty string to hide it from
/// accessibility when the symbol sits next to text saying the same thing.
class CareSymbol extends StatelessWidget {
  const CareSymbol({
    super.key,
    required this.kind,
    required this.color,
    this.size = 28,
    this.semanticLabel,
    this.fontFamily,
  });

  final CareSymbolKind kind;
  final Color color;
  final double size;
  final String? semanticLabel;
  final String? fontFamily;

  @override
  Widget build(BuildContext context) {
    final base = DefaultTextStyle.of(context).style;
    final painter = _CarePainter(
      kind: kind,
      color: color,
      fontFamily: fontFamily ?? base.fontFamily,
      fontFamilyFallback: base.fontFamilyFallback,
    );
    final child = CustomPaint(size: Size.square(size), painter: painter);
    final label = semanticLabel ?? careArt[kind]!.label;
    if (label.isEmpty) return ExcludeSemantics(child: child);
    return Semantics(label: label, image: true, child: child);
  }
}

class _CarePainter extends CustomPainter {
  _CarePainter({
    required this.kind,
    required this.color,
    required this.fontFamily,
    required this.fontFamilyFallback,
  });

  final CareSymbolKind kind;
  final Color color;
  final String? fontFamily;
  final List<String>? fontFamilyFallback;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide;
    if (side <= 0) return;
    final art = careArt[kind]!;
    canvas.save();
    canvas.translate((size.width - side) / 2, (size.height - side) / 2);
    canvas.scale(side / careViewBox);

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = _strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = color
      ..isAntiAlias = true;
    for (final d in art.strokes) {
      canvas.drawPath(cachedSvgPath(d), stroke);
    }
    final fill = Paint()
      ..style = PaintingStyle.fill
      ..color = color
      ..isAntiAlias = true;
    for (final d in art.fills) {
      canvas.drawPath(cachedSvgPath(d), fill);
    }

    final text = art.text;
    if (text != null) {
      final painter = TextPainter(
        text: TextSpan(
          text: text.text,
          style: TextStyle(
            color: color,
            fontSize: text.size,
            fontWeight: FontWeight.w700,
            fontFamily: fontFamily,
            fontFamilyFallback: fontFamilyFallback,
            height: 1,
            decoration: TextDecoration.none,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final baseline = painter.computeDistanceToActualBaseline(
        TextBaseline.alphabetic,
      );
      painter.paint(
        canvas,
        Offset(text.x - painter.width / 2, text.y - baseline),
      );
      painter.dispose();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CarePainter old) =>
      old.kind != kind ||
      old.color != color ||
      old.fontFamily != fontFamily ||
      !listEquals(old.fontFamilyFallback, fontFamilyFallback);
}
