/// Photographs to the share sheet on a phone, whose "Save Images" puts them in
/// Photos.
library;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:file_selector/file_selector.dart' as selector;
import 'package:share_plus/share_plus.dart';

import '../platform_support.dart';
import 'photo_handover_port.dart';

class PlatformPhotoHandover implements PhotoHandover {
  const PlatformPhotoHandover();

  @override
  bool get sharesToPhotos =>
      !platformUsesFilePickerForSharing(defaultTargetPlatform);

  @override
  Future<PhotoHandoverResult> hand(List<HandedPhoto> photos) async {
    if (platformUsesFilePickerForSharing(defaultTargetPlatform)) {
      var saved = false;
      for (final photo in photos) {
        final location = await selector.getSaveLocation(
          suggestedName: photo.name,
        );
        if (location == null) {
          return saved
              ? PhotoHandoverResult.done
              : PhotoHandoverResult.cancelled;
        }
        await selector.XFile.fromData(
          photo.bytes,
          mimeType: photo.mimeType,
          name: photo.name,
        ).saveTo(location.path);
        saved = true;
      }
      return saved ? PhotoHandoverResult.done : PhotoHandoverResult.cancelled;
    }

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
