/// Photographs to the share sheet on a phone, whose "Save Images" puts them in
/// Photos.
library;

import 'package:share_plus/share_plus.dart';

import 'photo_handover_port.dart';

class PlatformPhotoHandover implements PhotoHandover {
  const PlatformPhotoHandover();

  @override
  bool get sharesToPhotos => true;

  @override
  Future<PhotoHandoverResult> hand(List<HandedPhoto> photos) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [
          for (final photo in photos)
            XFile.fromData(
              photo.bytes,
              mimeType: photo.mimeType,
              name: photo.name,
            ),
        ],
        fileNameOverrides: [for (final photo in photos) photo.name],
      ),
    );
    return result.status == ShareResultStatus.dismissed
        ? PhotoHandoverResult.cancelled
        : PhotoHandoverResult.done;
  }
}
