/// A phone or desktop app: its data is its own and is kept.
library;

/// Asks to keep the app's data; true when it will be kept.
Future<bool?> requestPersistentStorage() async => true;

/// Whether the app's data is kept, or null when that cannot be told.
Future<bool?> isStoragePersisted() async => true;
