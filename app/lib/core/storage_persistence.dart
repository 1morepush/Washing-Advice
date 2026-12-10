/// Whether the platform has promised to keep the app's data.
///
/// A browser may clear a site's storage — its database and its pictures —
/// when the phone runs short of space, unless the site has asked to be kept
/// and been told yes. That is `navigator.storage.persist()`, and it is asked
/// for once at every launch, which costs nothing when the answer is already
/// yes. A phone app's data is the app's own and is never cleared that way.
library;

export 'storage_persistence_native.dart'
    if (dart.library.js_interop) 'storage_persistence_web.dart';
