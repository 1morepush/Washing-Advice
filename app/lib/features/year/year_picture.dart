/// The year on one card, drawn like the outfit picture and shared like it.
///
/// Drawn rather than photographed off the screen, so it is the same on every
/// phone, and it holds only what the person can see on it: no prices they
/// paid, only the cost of a wear.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../data/images/image_store.dart';
import '../outfits/outfit_picture.dart';
import '../../widgets/wide_layout.dart';

Future<void> showYearPicture(BuildContext context, YearReview review) =>
    showSheet<void>(
      context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => Consumer(
        builder: (_, ref, _) => SharePictureSheet(
          heading: 'Your ${review.year}',
          failure: "Couldn't draw your year.",
          fileName: 'my-${review.year}-in-clothes.png',
          saveKey: const ValueKey('save-year-picture'),
          draw: () =>
              drawYearPicture(review, images: ref.read(imageStoreProvider)),
        ),
      ),
    );

/// What goes on the card, as a label and a value, in the order drawn.
List<(String, String)> yearFacts(YearReview review) => [
  if (review.topWorn.firstOrNull case (:final item, :final wears))
    ('Most worn', '${item.displayName}, $wears times'),
  if (review.bestValue case final WardrobeItem item)
    (
      'Best value',
      '${item.displayName}, '
          '${formatMoney(item.costPerWear!, item.purchase!.currencyCode)} a wear',
    ),
  if (review.favoriteColor case (:final family, share: _))
    ('Favorite color', family.label),
  if (review.forgotten.isNotEmpty)
    (
      'Forgotten',
      review.forgotten.length == 1
          ? '1 thing not worn once'
          : '${review.forgotten.length} things not worn once',
    ),
];

Future<Uint8List> drawYearPicture(
  YearReview review, {
  required ImageStore images,
}) async {
  const w = outfitPictureWidth * 1.0;
  const h = outfitPictureHeight * 1.0;
  const edge = 80.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h))
    ..drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = pictureGround);

  drawPictureText(
    canvas,
    'My ${review.year} in clothes',
    const Rect.fromLTWH(edge, 60, w - edge * 2, 90),
    size: 64,
    weight: FontWeight.w800,
  );
  drawPictureText(
    canvas,
    '${review.garmentsWorn} garments worn, ${review.wears} wears',
    const Rect.fromLTWH(edge, 150, w - edge * 2, 60),
    size: 34,
  );

  // The most worn piece is the picture. Without a photograph it is a
  // tile of its color, as on an outfit picture.
  const stage = Rect.fromLTWH(edge, 240, w - edge * 2, 540);
  final star = review.mostWorn;
  final photo = star == null ? null : await decodeGarmentPicture(images, star);
  if (photo != null) {
    paintImage(
      canvas: canvas,
      rect: stage,
      image: photo,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.high,
    );
    photo.dispose();
  } else if (star != null) {
    drawGarmentSwatch(canvas, stage, star);
  }

  var top = 820.0;
  for (final (label, value) in yearFacts(review)) {
    drawPictureText(
      canvas,
      label,
      Rect.fromLTWH(edge, top, 290, 100),
      size: 32,
      weight: FontWeight.w500,
      align: TextAlign.left,
    );
    drawPictureText(
      canvas,
      value,
      Rect.fromLTWH(edge + 310, top, w - edge * 2 - 310, 100),
      size: 38,
      weight: FontWeight.w800,
      align: TextAlign.left,
    );
    top += 118;
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(outfitPictureWidth, outfitPictureHeight);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}
