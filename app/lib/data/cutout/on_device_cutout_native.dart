/// Not a browser: no on-device cutout yet, so the server is asked.
library;

import 'dart:typed_data';

import 'on_device_cutout.dart';

class PlatformOnDeviceCutter implements OnDeviceCutter {
  const PlatformOnDeviceCutter();

  @override
  Future<Uint8List?> cut(Uint8List imageBytes) async => null;
}
