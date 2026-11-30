/// A [PhotoHandover] that remembers what it was handed instead of opening a
/// share sheet, which a test does not have.
library;

import 'package:washing_advice/data/photos/photo_handover_port.dart';

class RecordingPhotoHandover implements PhotoHandover {
  RecordingPhotoHandover({
    this.sharesToPhotos = true,
    this.answer = PhotoHandoverResult.done,
  });

  @override
  final bool sharesToPhotos;

  /// What every hand-over answers.
  PhotoHandoverResult answer;

  /// Each hand-over, in the order they were asked for.
  final List<List<HandedPhoto>> handed = [];

  @override
  Future<PhotoHandoverResult> hand(List<HandedPhoto> photos) async {
    handed.add(photos);
    return answer;
  }
}
