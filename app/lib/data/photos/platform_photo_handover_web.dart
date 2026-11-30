/// Photographs to the share sheet in a browser, which is where the app is
/// mostly used.
///
/// An iPhone's Safari, and the home-screen app built on it, can share files:
/// the sheet it opens has "Save Images", which puts them in Photos where
/// Depop's picker finds them. A browser that cannot share files — most desktop
/// ones — downloads them instead, one file each.
library;

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'photo_handover_port.dart';

class PlatformPhotoHandover implements PhotoHandover {
  const PlatformPhotoHandover();

  @override
  bool get sharesToPhotos => _canShareFiles;

  /// Whether this browser shares image files. Asked once: the answer does
  /// not change while the page is open, and the probe makes a file.
  static final bool _canShareFiles = _probe();

  static bool _probe() {
    try {
      final probe = web.File(
        <JSAny>[Uint8List(1).toJS].toJS,
        'probe.jpg',
        web.FilePropertyBag(type: 'image/jpeg'),
      );
      return web.window.navigator.canShare(
        web.ShareData(files: <web.File>[probe].toJS),
      );
    } on Object {
      // No Web Share at all: an older browser, or a desktop one.
      return false;
    }
  }

  @override
  Future<PhotoHandoverResult> hand(List<HandedPhoto> photos) async {
    final files = [
      for (final photo in photos)
        web.File(
          <JSAny>[photo.bytes.toJS].toJS,
          photo.name,
          web.FilePropertyBag(type: photo.mimeType),
        ),
    ];
    if (_canShareFiles) {
      try {
        // Called before any await, so the tap that asked is still fresh.
        await web.window.navigator
            .share(web.ShareData(files: files.toJS))
            .toDart;
        return PhotoHandoverResult.done;
      } on Object catch (error) {
        // AbortError is the person closing the sheet. Anything else — a
        // browser that turned the files down after all — falls through to
        // downloading them.
        if (_isAbort(error)) return PhotoHandoverResult.cancelled;
      }
    }
    return _download(files);
  }

  /// Whether [error] is the AbortError a closed share sheet rejects with.
  ///
  /// Read from its text, not its type: a JS exception reaches Dart wrapped
  /// differently by the JavaScript and WebAssembly builds, and its text names
  /// it in both.
  static bool _isAbort(Object error) => error.toString().contains('AbortError');

  static PhotoHandoverResult _download(List<web.File> files) {
    try {
      for (final file in files) {
        final url = web.URL.createObjectURL(file);
        final link = web.HTMLAnchorElement()
          ..href = url
          ..download = file.name
          ..style.display = 'none';
        web.document.body?.append(link);
        link.click();
        link.remove();
        Future<void>.delayed(
          const Duration(seconds: 30),
          () => web.URL.revokeObjectURL(url),
        );
      }
      return PhotoHandoverResult.done;
    } on Object {
      return PhotoHandoverResult.failed;
    }
  }
}
