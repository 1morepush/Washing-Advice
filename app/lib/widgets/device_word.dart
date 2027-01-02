/// What to call the thing the app is running on.
library;

import '../features/sync/link_screen.dart' show isComputer;

/// "computer" or "phone", for "kept on this phone". Most of the words were
/// written for a phone, and on Windows they were about some other device.
String get deviceWord => isComputer ? 'computer' : 'phone';
