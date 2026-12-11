/// A cutout made in the browser: `web/cutout/cutout.js` decodes the
/// photograph, runs the model and encodes the PNG; the maths between is
/// [refineCutout].
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:web/web.dart' as web;

import 'mask_refine.dart';
import 'on_device_cutout.dart';

/// The model's square input.
const int _side = 320;

@JS('waCutout')
external _Bridge? get _bridge;

extension type _Bridge(JSObject _) implements JSObject {
  external bool get supported;
  external JSPromise<_Decoded> decode(
    JSUint8Array bytes,
    int maxEdge,
    int side,
  );
  external JSPromise<JSFloat32Array> infer(JSFloat32Array input, int side);
  external JSPromise<JSUint8Array> encodePng(
    JSUint8Array rgba,
    int width,
    int height,
  );
}

extension type _Decoded(JSObject _) implements JSObject {
  external int get width;
  external int get height;
  external JSUint8Array get rgba;
  external JSUint8Array get small;
}

/// The bridge script, loaded once.
Future<_Bridge?>? _loading;

Future<_Bridge?> _load() => _loading ??= () async {
  if (_bridge case final bridge?) return bridge;
  final done = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = 'cutout/cutout.js'
    ..async = true;
  script.onload = ((web.Event _) => done.complete()).toJS;
  script.onerror = ((web.Event _) => done.completeError(
    StateError('cutout.js did not load'),
  )).toJS;
  web.document.head?.append(script);
  await done.future;
  return _bridge;
}();

class PlatformOnDeviceCutter implements OnDeviceCutter {
  const PlatformOnDeviceCutter();

  @override
  Future<Uint8List?> cut(Uint8List imageBytes) async {
    try {
      final bridge = await _load();
      if (bridge == null || !bridge.supported) return null;

      final decoded = await bridge.decode(imageBytes.toJS, 768, _side).toDart;
      final input = modelInput(decoded.small.toDart, _side);
      final output = await bridge.infer(input.toJS, _side).toDart;

      final cutout = refineCutout(
        rgba: decoded.rgba.toDart,
        width: decoded.width,
        height: decoded.height,
        modelOutput: output.toDart,
        side: _side,
      );
      if (cutout == null || !cutout.isPlausible) return null;

      final png = await bridge
          .encodePng(cutout.rgba.toJS, cutout.width, cutout.height)
          .toDart;
      return png.toDart;
    } on Object catch (error) {
      // Whatever went wrong here, the server can still be asked.
      _loading = null;
      debugPrint('On-device cutout unavailable: $error');
      return null;
    }
  }
}
