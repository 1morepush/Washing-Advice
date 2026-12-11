/// Making a cutout on the phone, where the platform can.
///
/// In a browser the same small model the server runs (u2netp) runs on the
/// phone through ONNX Runtime Web: the photograph never leaves it, there is no
/// waiting for a sleeping server, and it works with no signal. Anything that
/// stops that — an old browser, the model not downloaded yet and no network,
/// a photograph the model cannot separate — answers null, and the caller asks
/// the server as before. A phone app built natively answers null always, for
/// now, and uses the server.
library;

import 'dart:typed_data';

export 'on_device_cutout_native.dart'
    if (dart.library.js_interop) 'on_device_cutout_web.dart';

abstract interface class OnDeviceCutter {
  /// A transparent PNG of the garment in [imageBytes], or null when it could
  /// not be made here and the server should be asked.
  Future<Uint8List?> cut(Uint8List imageBytes);
}
