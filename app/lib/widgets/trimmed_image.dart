/// A picture drawn by what can be seen in it, not by the frame it came in.
///
/// A cutout is stored the size of the photograph it was cut from, so that the
/// editor can lay one over the other. Most of that frame is empty once the
/// background has gone, and a garment drawn by its frame is small however large
/// the box is. Here the frame is measured and the garment itself is what fills
/// the box. The stored picture is never changed.
library;

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'motion.dart';

/// Alpha at or below this is empty: the feathered edge's faintest pixels must
/// not keep a whole margin alive.
const _visibleAlpha = 12;

/// Room left around the garment, as a share of its longer edge.
const _margin = 0.02;

/// The longest side of the copy that is measured. Enough to place an edge to
/// half a percent, and a few hundred times quicker to read than the original.
const _sampleExtent = 256;

/// Where [image] is not empty, in its own pixels, with a little room round it.
///
/// The whole picture for a photograph, which is opaque to its corners, and for
/// one that has nothing in it or cannot be read back.
Future<Rect> visiblePart(ui.Image image) async {
  final whole = Offset.zero & Size(image.width + 0.0, image.height + 0.0);
  final scale = math.min(1.0, _sampleExtent / whole.longestSide);
  final width = math.max(1, (whole.width * scale).round());
  final height = math.max(1, (whole.height * scale).round());

  final ByteData? data;
  try {
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      whole,
      Rect.fromLTWH(0, 0, width + 0.0, height + 0.0),
      Paint()..filterQuality = FilterQuality.medium,
    );
    final picture = recorder.endRecording();
    final sample = await picture.toImage(width, height);
    picture.dispose();
    data = await sample.toByteData();
    sample.dispose();
  } on Object {
    // Drawn by its frame, as it always was, is better than not drawn.
    return whole;
  }
  if (data == null) return whole;

  var left = width, top = height, right = -1, bottom = -1;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (data.getUint8((y * width + x) * 4 + 3) <= _visibleAlpha) continue;
      left = math.min(left, x);
      right = math.max(right, x);
      top = math.min(top, y);
      bottom = math.max(bottom, y);
    }
  }
  if (right < 0) return whole;

  final across = whole.width / width, down = whole.height / height;
  final seen = Rect.fromLTRB(
    left * across,
    top * down,
    (right + 1) * across,
    (bottom + 1) * down,
  );
  return seen.inflate(seen.longestSide * _margin).intersect(whole);
}

/// Where to draw a picture of size [image] so that [visible] is as large as
/// [box] allows, in the middle of it, and no more than [maxUpscale] times the
/// size it is stored at.
Rect placeVisible({
  required Size image,
  required Rect visible,
  required Size box,
  required double maxUpscale,
}) {
  final scale = math.min(
    maxUpscale,
    math.min(box.width / visible.width, box.height / visible.height),
  );
  return Rect.fromLTWH(
    (box.width - visible.width * scale) / 2 - visible.left * scale,
    (box.height - visible.height * scale) / 2 - visible.top * scale,
    image.width * scale,
    image.height * scale,
  );
}

/// [provider]'s picture, its visible part filling the box.
///
/// [fallback] stands in until it has loaded, and if it never does.
class TrimmedImage extends StatefulWidget {
  const TrimmedImage({
    required this.provider,
    required this.fallback,
    this.semanticLabel,
    super.key,
  });

  final ImageProvider provider;
  final Widget fallback;
  final String? semanticLabel;

  /// How far past its stored size a picture is enlarged. A small garment in a
  /// big window stops here: past about this it is a blur, and no easier to
  /// recognise.
  static const double maxUpscale = 3;

  @override
  State<TrimmedImage> createState() => _TrimmedImageState();
}

class _TrimmedImageState extends State<TrimmedImage> {
  ImageStream? _stream;
  late final _listener = ImageStreamListener(_arrived, onError: _lost);
  ImageInfo? _info;
  Rect? _visible;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolve();
  }

  // Even for an equal provider: a cutout that was redone is stored under the
  // name it had, and asking again is what finds the new picture. It costs a
  // look in the cache when nothing has changed.
  @override
  void didUpdateWidget(TrimmedImage old) {
    super.didUpdateWidget(old);
    _resolve();
  }

  void _resolve() {
    final stream = widget.provider.resolve(
      createLocalImageConfiguration(context),
    );
    if (stream.key == _stream?.key) return;
    _stream?.removeListener(_listener);
    _stream = stream..addListener(_listener);
  }

  void _arrived(ImageInfo info, bool _) {
    // The listener's copy is ours to let go of.
    final old = _info;
    setState(() => _info = info);
    old?.dispose();
    _measure(info);
  }

  Future<void> _measure(ImageInfo info) async {
    final image = info.image.clone();
    final visible = await visiblePart(image);
    image.dispose();
    if (mounted && identical(info, _info)) setState(() => _visible = visible);
  }

  void _lost(Object _, StackTrace? _) {
    final old = _info;
    setState(() => _info = null);
    old?.dispose();
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    _info?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = _info?.image;
    if (image == null) return widget.fallback;
    final size = Size(image.width + 0.0, image.height + 0.0);

    return LayoutBuilder(
      builder: (context, constraints) => Stack(
        children: [
          // Measured a moment after it is first drawn, and it grows into place
          // rather than jumping. What runs past the box is the empty margin.
          AnimatedPositioned.fromRect(
            duration: motion(context, quick),
            curve: Curves.easeOut,
            rect: placeVisible(
              image: size,
              visible: _visible ?? Offset.zero & size,
              box: constraints.biggest,
              maxUpscale: TrimmedImage.maxUpscale,
            ),
            child: Semantics(
              image: widget.semanticLabel != null,
              label: widget.semanticLabel,
              child: RawImage(
                image: image,
                // The box has the picture's shape already. Said anyway, because
                // the picture flying back to the wardrobe is stretched by
                // whatever this says on the way.
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
