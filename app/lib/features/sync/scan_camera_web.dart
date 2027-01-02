/// A phone's camera, through the browser.
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

import 'qr_reader.dart';
import 'scan_camera.dart';

ScanCamera? get deviceScanCamera {
  final phone =
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;
  // Missing altogether on a page that was not opened over https.
  final offered = (web.window.navigator as JSObject).has('mediaDevices');
  return phone && offered ? _build : null;
}

Widget _build({
  required ValueChanged<String> onText,
  required ValueChanged<String> onProblem,
}) => _CameraView(onText: onText, onProblem: onProblem);

class _CameraView extends StatefulWidget {
  const _CameraView({required this.onText, required this.onProblem});

  final ValueChanged<String> onText;
  final ValueChanged<String> onProblem;

  @override
  State<_CameraView> createState() => _CameraViewState();
}

class _CameraViewState extends State<_CameraView> {
  /// The side of the square that is read: enough for a code on a monitor a
  /// little way off, and small enough to read several times a second.
  static const _side = 800;

  web.HTMLVideoElement? _video;
  web.MediaStream? _stream;
  Timer? _looking;
  Timer? _waiting;

  /// Which opening of the camera is the current one. An answer to an earlier
  /// one, which may come long after, is not wanted.
  int _run = 0;

  /// An iPhone can hand back a black or frozen picture after the app has been
  /// away, with nothing to say that it has. So the camera is let go on the way
  /// out and opened afresh on the way back.
  late final AppLifecycleListener _life;

  late final web.HTMLCanvasElement _canvas = web.HTMLCanvasElement()
    ..width = _side
    ..height = _side;
  late final _brush =
      _canvas.getContext(
            '2d',
            web.CanvasRenderingContext2DSettings(willReadFrequently: true),
          )
          as web.CanvasRenderingContext2D?;

  @override
  void initState() {
    super.initState();
    _life = AppLifecycleListener(
      onHide: _release,
      onShow: () {
        final video = _video;
        if (video != null) unawaited(_start(video));
      },
    );
  }

  void _created(Object element) {
    if (!mounted) return;
    final video = element as web.HTMLVideoElement;
    // Without the first two an iPhone plays the picture full screen, or not at
    // all.
    video
      ..setAttribute('playsinline', '')
      ..muted = true
      ..autoplay = true;
    video.style
      ..width = '100%'
      ..height = '100%'
      ..objectFit = 'cover';
    _video = video;
    unawaited(_start(video));
  }

  Future<void> _start(web.HTMLVideoElement video) async {
    _release();
    final run = _run;
    // Wishes and not demands: a camera that cannot manage them still opens.
    final wanted = web.MediaStreamConstraints(
      audio: false.toJS,
      video: web.MediaTrackConstraints(
        facingMode: 'environment'.toJS,
        width: 1920.toJS,
        height: 1080.toJS,
      ),
    );
    final web.MediaStream stream;
    try {
      stream = await web.window.navigator.mediaDevices
          .getUserMedia(wanted)
          .toDart;
    } on Object catch (error) {
      _fail(run, '$error');
      return;
    }
    // Left while the phone was asking for permission: let go of it at once, or
    // its light stays on.
    if (!mounted || run != _run) {
      _stop(stream);
      return;
    }
    _stream = stream;
    for (final track in stream.getTracks().toDart) {
      // Taken away by the phone. Stopping it ourselves does not come here.
      track.addEventListener('ended', ((web.Event _) => _fail(run, '')).toJS);
    }
    video.srcObject = stream;
    // Whether it plays is judged by whether there is a picture, below.
    unawaited(video.play().toDart.then((_) {}, onError: (Object _) {}));
    _looking = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) => _look(video),
    );
    // An iPhone can open the camera and never send a picture, without an error.
    _waiting = Timer(const Duration(seconds: 8), () {
      if (video.videoWidth == 0) _fail(run, '');
    });
  }

  void _fail(int run, String error) {
    if (!mounted || run != _run) return;
    _release();
    widget.onProblem(_reason(error));
  }

  static String _reason(String error) {
    if (error.contains('NotAllowed')) {
      return 'The app was not allowed to use the camera. Close it, open it '
          'again and choose Allow. If it does not ask, look for the camera '
          'permission in your phone\'s settings. Or copy the code on the other '
          'device and paste it here.';
    }
    return 'The camera gave no picture. Close the app completely, open it '
        'again and try once more, or copy the code on the other device and '
        'paste it here.';
  }

  void _look(web.HTMLVideoElement video) {
    final across = video.videoWidth;
    final down = video.videoHeight;
    final brush = _brush;
    if (!mounted || across == 0 || down == 0 || brush == null) return;

    // The middle square, which is the part on show.
    final side = across < down ? across : down;
    brush.drawImage(
      video,
      (across - side) / 2,
      (down - side) / 2,
      side,
      side,
      0,
      0,
      _side,
      _side,
    );
    final data = brush.getImageData(0, 0, _side, _side).data.toDart;
    final text = readQr(
      Uint8List.view(data.buffer, data.offsetInBytes, data.length),
      _side,
      _side,
    );
    if (text != null) widget.onText(text);
  }

  /// Lets go of the camera, and of any opening of it still under way.
  void _release() {
    _run++;
    _looking?.cancel();
    _waiting?.cancel();
    final stream = _stream;
    _stream = null;
    if (stream != null) _stop(stream);
    _video?.srcObject = null;
  }

  static void _stop(web.MediaStream stream) {
    for (final track in stream.getTracks().toDart) {
      track.stop();
    }
  }

  @override
  void dispose() {
    _life.dispose();
    _release();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      HtmlElementView.fromTagName(tagName: 'video', onElementCreated: _created);
}
