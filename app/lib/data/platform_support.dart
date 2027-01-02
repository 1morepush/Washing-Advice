import 'package:flutter/foundation.dart' show TargetPlatform;

bool platformCanUseCamera(TargetPlatform platform) =>
    platform == TargetPlatform.android || platform == TargetPlatform.iOS;

bool platformSupportsEveningNotifications(TargetPlatform platform) =>
    platform == TargetPlatform.android || platform == TargetPlatform.iOS;

bool platformUsesFilePickerForSharing(TargetPlatform platform) =>
    platform == TargetPlatform.windows;
