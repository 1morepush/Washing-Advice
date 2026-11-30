/// Getting a listing's photographs off the app and into the phone's photo
/// library, where Depop's photo picker looks.
///
/// The one part of posting on Depop that is not text. A download would land in
/// Files, which Depop's picker does not show, so on a phone this is the share
/// sheet, whose "Save Images" puts them in Photos. Everything above this line
/// asks for photographs to be handed over; a test hands in a fake that
/// remembers what it was given.
library;

import 'dart:typed_data';

/// One photograph to hand over.
final class HandedPhoto {
  const HandedPhoto({
    required this.name,
    required this.bytes,
    required this.mimeType,
  });

  /// A file name that sorts in listing order: `listing-1-cover.jpg`.
  final String name;
  final Uint8List bytes;
  final String mimeType;
}

/// What became of photographs handed to the person.
enum PhotoHandoverResult {
  /// The share sheet took them, or they were downloaded.
  done,

  /// The person closed the share sheet without choosing anything.
  cancelled,

  /// Nothing could take them: no share sheet that takes files, and no
  /// download either.
  failed,
}

abstract interface class PhotoHandover {
  /// Whether [hand] opens a share sheet (true) or downloads files (false),
  /// which changes what the button should promise.
  bool get sharesToPhotos;

  /// Hands [photos] over in the order given.
  ///
  /// Called straight from a tap, with the bytes already read: a browser opens
  /// a share sheet only while the tap that asked for it is still fresh, and an
  /// await in between can use that up.
  Future<PhotoHandoverResult> hand(List<HandedPhoto> photos);
}

/// The MIME type of an image, from its first bytes.
///
/// Stored photographs are JPEG from the camera and PNG from a cutout, and the
/// image store keeps no type beside them, so the bytes say which.
String imageMimeType(Uint8List bytes) {
  bool starts(List<int> magic) {
    if (bytes.length < magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[i] != magic[i]) return false;
    }
    return true;
  }

  if (starts(const [0x89, 0x50, 0x4E, 0x47])) return 'image/png';
  if (starts(const [0x52, 0x49, 0x46, 0x46]) &&
      bytes.length > 11 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return 'image/webp';
  }
  return 'image/jpeg';
}

/// The file extension for [mimeType].
String imageExtension(String mimeType) => switch (mimeType) {
  'image/png' => 'png',
  'image/webp' => 'webp',
  _ => 'jpg',
};
