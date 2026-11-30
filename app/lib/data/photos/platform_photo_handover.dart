/// The real [PhotoHandover] for whichever platform this is built for, chosen
/// at compile time as the backup files are.
library;

export 'platform_photo_handover_native.dart'
    if (dart.library.js_interop) 'platform_photo_handover_web.dart';
