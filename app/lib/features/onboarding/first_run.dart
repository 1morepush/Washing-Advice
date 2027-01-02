/// Whether this is somebody's first time here.
library;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';

/// How long the first launch waits to find out whether there is a wardrobe.
/// It happens before the first frame, so it may not wait for ever.
const _patience = Duration(seconds: 5);

/// Whether to open on the welcome: never seen, and nothing here to lose.
///
/// Everybody who had the app before there was a welcome has never seen it
/// either, so that alone is not enough. A wardrobe, a linked device or a server
/// somebody set up all mean this is not a new person, and then it is recorded
/// as seen so that the question is not asked at every launch.
///
/// When the wardrobe cannot be read the answer is no, and nothing is recorded:
/// "Start fresh" is the last thing to say to somebody whose clothes are there
/// and not loading.
Future<bool> needsWelcome(
  ProviderContainer container, {
  Duration patience = _patience,
}) async {
  final settings = container.read(settingsStoreProvider);
  if (settings.welcomed) return false;

  try {
    final known =
        settings.syncToken != null ||
        settings.hasSavedBackendUrl ||
        // Given-away and deleted garments too: an emptied wardrobe is not new.
        await container
                .read(wardrobeRepositoryProvider)
                .count(const WardrobeQuery(includeRemoved: true))
                .timeout(patience) >
            0;
    if (known) await settings.setWelcomed();
    return !known;
  } on Object catch (error) {
    debugPrint('Washing Advice could not tell whether it is new: $error');
    return false;
  }
}
