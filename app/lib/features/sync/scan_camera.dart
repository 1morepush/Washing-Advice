/// The camera, for scanning another device's code from inside the app.
///
/// An iPhone's own camera opens the link in Safari, and the app on the Home
/// Screen shares no storage with Safari, so a wardrobe linked there is not the
/// one behind the icon. Looking through the camera from in here links this one.
///
/// Every picture is read on the device and dropped. None is kept or sent.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'scan_camera_stub.dart'
    if (dart.library.js_interop) 'scan_camera_web.dart';

/// Builds the camera's picture. It calls [onText] with whatever a QR code says,
/// perhaps several times, and [onProblem] if there is no picture to be had. The
/// camera is let go when the widget goes.
typedef ScanCamera =
    Widget Function({
      required ValueChanged<String> onText,
      required ValueChanged<String> onProblem,
    });

/// Null where there is no camera to point: a computer shows the code instead.
/// Overridden in tests.
final scanCameraProvider = Provider<ScanCamera?>((ref) => deviceScanCamera);
