/// A picture of an outfit, laid out flat, to save or send.
///
/// The garments' cutouts (or their photographs, where there is no cutout) are
/// drawn on a plain light ground in the core's arrangement ([flatLay]): top
/// above bottoms, shoes below, a jacket beside, small things down the side.
/// A garment with no picture at all is drawn as a soft tile of its colour with
/// its name, so the outfit is still whole.
///
/// Drawn on the phone; nothing is sent anywhere. The picture is made when the
/// sheet opens, so that the Save tap can hand it over straight away: a browser
/// opens the share sheet only while the tap is fresh.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../data/images/image_store.dart';
import '../../data/photos/photo_handover_port.dart';
import '../../widgets/wide_layout.dart';

/// The picture's size in pixels: 4:5, sharp on a phone.
const outfitPictureWidth = 1080;
const outfitPictureHeight = 1350;

const pictureGround = Color(0xFFF5F2ED);
const pictureInk = Color(0xFF2B2A28);

/// Draws [items] as a flat lay and returns the PNG bytes.
Future<Uint8List> drawOutfitPicture(
  List<WardrobeItem> items, {
  required ImageStore images,
  String? title,
}) async {
  const w = outfitPictureWidth * 1.0;
  const h = outfitPictureHeight * 1.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));
  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()..color = pictureGround,
  );

  // The title takes a band at the foot; the garments get the rest.
  final hasTitle = title != null && title.trim().isNotEmpty;
  final area = hasTitle ? h - 110 : h;

  for (final piece in flatLay(items)) {
    final box = Rect.fromLTWH(
      piece.rect.left * w,
      piece.rect.top * area,
      piece.rect.width * w,
      piece.rect.height * area,
    ).deflate(14);
    final image = await decodeGarmentPicture(images, piece.item);
    if (image != null) {
      paintImage(
        canvas: canvas,
        rect: box,
        image: image,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
      );
      image.dispose();
    } else {
      drawGarmentSwatch(canvas, box, piece.item);
    }
  }

  if (hasTitle) {
    drawPictureText(
      canvas,
      title.trim(),
      Rect.fromLTWH(60, h - 100, w - 120, 70),
      size: 40,
      weight: FontWeight.w700,
    );
  }

  final picture = recorder.endRecording();
  final image = await picture.toImage(outfitPictureWidth, outfitPictureHeight);
  picture.dispose();
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

Future<ui.Image?> decodeGarmentPicture(
  ImageStore images,
  WardrobeItem item,
) async {
  final uri = item.photos.displayImageUri;
  if (uri == null) return null;
  try {
    final bytes = await images.read(uri);
    if (bytes == null || bytes.isEmpty) return null;
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 900);
    final frame = await codec.getNextFrame();
    codec.dispose();
    return frame.image;
  } on Object {
    // Not an image after all, or one the browser cannot read: the swatch.
    return null;
  }
}

/// A garment with no photograph: its color and its name.
void drawGarmentSwatch(Canvas canvas, Rect box, WardrobeItem item) {
  final colors = item.colors.value.colors;
  final fill = colors.isEmpty
      ? const Color(0xFFD9D4CC)
      : Color(0xFF000000 | colors.first.rgb);
  final side = box.shortestSide * 0.8;
  final tile = Rect.fromCenter(center: box.center, width: side, height: side);
  canvas.drawRRect(
    RRect.fromRectAndRadius(tile, Radius.circular(side * 0.12)),
    Paint()..color = fill,
  );
  final dark = fill.computeLuminance() < 0.45;
  drawPictureText(
    canvas,
    item.name,
    tile.deflate(side * 0.1),
    size: (side * 0.11).clamp(18, 34),
    color: dark ? Colors.white : pictureInk,
  );
}

void drawPictureText(
  Canvas canvas,
  String text,
  Rect box, {
  required double size,
  FontWeight weight = FontWeight.w600,
  Color color = pictureInk,
  TextAlign align = TextAlign.center,
}) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: 1.2,
      ),
    ),
    textAlign: align,
    textDirection: TextDirection.ltr,
    maxLines: 3,
    ellipsis: '…',
  )..layout(maxWidth: box.width);
  painter.paint(
    canvas,
    Offset(
      align == TextAlign.center
          ? box.left + (box.width - painter.width) / 2
          : box.left,
      box.top + (box.height - painter.height) / 2,
    ),
  );
  painter.dispose();
}

/// Opens the sheet that draws [items] and offers to save the picture.
Future<void> showOutfitPicture(
  BuildContext context, {
  required List<WardrobeItem> items,
  String? title,
}) => showSheet<void>(
  context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => OutfitPictureSheet(items: items, title: title),
);

class OutfitPictureSheet extends ConsumerWidget {
  const OutfitPictureSheet({super.key, required this.items, this.title});

  final List<WardrobeItem> items;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SharePictureSheet(
    heading: 'Outfit picture',
    failure: "Couldn't draw this outfit.",
    fileName: 'outfit-${_slug(title)}.png',
    saveKey: const ValueKey('save-outfit-picture'),
    draw: () => drawOutfitPicture(
      items,
      images: ref.read(imageStoreProvider),
      title: title,
    ),
  );
}

/// Draws a picture, shows it, and offers to save or send it.
class SharePictureSheet extends ConsumerStatefulWidget {
  const SharePictureSheet({
    required this.heading,
    required this.failure,
    required this.fileName,
    required this.draw,
    this.saveKey,
    super.key,
  });

  final String heading;

  /// Said in place of the picture when it could not be drawn.
  final String failure;
  final String fileName;
  final Future<Uint8List> Function() draw;
  final Key? saveKey;

  @override
  ConsumerState<SharePictureSheet> createState() => _SharePictureSheetState();
}

class _SharePictureSheetState extends ConsumerState<SharePictureSheet> {
  Uint8List? _png;
  Object? _error;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _draw();
  }

  Future<void> _draw() async {
    try {
      final png = await widget.draw();
      if (mounted) setState(() => _png = png);
    } on Object catch (error) {
      if (mounted) setState(() => _error = error);
    }
  }

  Future<void> _save(Uint8List png) async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final result = await ref.read(photoHandoverProvider).hand([
      HandedPhoto(name: widget.fileName, bytes: png, mimeType: 'image/png'),
    ]);
    if (!mounted) return;
    setState(() => _saving = false);
    if (result == PhotoHandoverResult.failed) {
      messenger.showSnackBar(
        const SnackBar(content: Text("The picture couldn't be saved.")),
      );
    } else if (result == PhotoHandoverResult.done) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final png = _png;
    final sharesToPhotos = ref.watch(photoHandoverProvider).sharesToPhotos;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.heading,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.55,
              ),
              child: AspectRatio(
                aspectRatio: flatLayAspect,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: png != null
                      ? Image.memory(png, fit: BoxFit.contain)
                      : ColoredBox(
                          color: pictureGround,
                          child: Center(
                            child: _error != null
                                ? Text(
                                    widget.failure,
                                    style: const TextStyle(color: pictureInk),
                                  )
                                : const CircularProgressIndicator(),
                          ),
                        ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: widget.saveKey,
              onPressed: png == null || _saving ? null : () => _save(png),
              icon: Icon(
                sharesToPhotos ? Icons.ios_share : Icons.download_outlined,
              ),
              label: Text(sharesToPhotos ? 'Save or send' : 'Download'),
            ),
          ],
        ),
      ),
    );
  }
}

String _slug(String? title) {
  final words = (title ?? '')
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return words.isEmpty ? 'flat-lay' : words;
}
