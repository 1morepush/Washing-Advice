/// A browser: asks it to keep the app's data, through the Storage API.
library;

import 'dart:js_interop';

import 'package:web/web.dart' as web;

/// Asks to keep the app's data; true when it will be kept, null when this
/// browser has no way to ask.
Future<bool?> requestPersistentStorage() async {
  try {
    return (await web.window.navigator.storage.persist().toDart).toDart;
  } on Object {
    return null;
  }
}

/// Whether the app's data is kept, or null when that cannot be told.
Future<bool?> isStoragePersisted() async {
  try {
    return (await web.window.navigator.storage.persisted().toDart).toDart;
  } on Object {
    return null;
  }
}
