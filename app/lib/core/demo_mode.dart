/// Whether the app is running as the public, in-memory demo build.
///
/// The shipping app leaves this false. `lib/main_demo.dart` overrides it to
/// true so browser-level features that would affect the real app on the same
/// origin (such as clearing all caches or unregistering service workers) can
/// refuse cleanly without pulling demo code into the main entry point.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

final isDemoModeProvider = Provider<bool>((ref) => false);
