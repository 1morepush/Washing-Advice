import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter_test/flutter_test.dart';
import 'package:washing_advice/data/platform_support.dart';

void main() {
  test('camera is reserved for platforms with a camera flow', () {
    expect(platformCanUseCamera(TargetPlatform.android), isTrue);
    expect(platformCanUseCamera(TargetPlatform.iOS), isTrue);
    expect(platformCanUseCamera(TargetPlatform.windows), isFalse);
    expect(platformCanUseCamera(TargetPlatform.macOS), isFalse);
  });

  test('desktop does not offer unsupported reminders or share sheets', () {
    expect(
      platformSupportsEveningNotifications(TargetPlatform.windows),
      isFalse,
    );
    expect(platformUsesFilePickerForSharing(TargetPlatform.windows), isTrue);
    expect(
      platformSupportsEveningNotifications(TargetPlatform.android),
      isTrue,
    );
    expect(platformUsesFilePickerForSharing(TargetPlatform.android), isFalse);
  });
}
