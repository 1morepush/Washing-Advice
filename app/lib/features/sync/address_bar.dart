/// Takes a pairing code out of the browser's address bar.
///
/// The code is the key to a wardrobe, and an address is somewhere it would be
/// kept: in the bar, in the history behind Back, in a bookmark. Overwritten in
/// place, the page that carried it is a page that never did. (A browser may
/// still list the link it was first opened with in its own history. Nothing a
/// page can do reaches that.)
library;

export 'address_bar_stub.dart'
    if (dart.library.js_interop) 'address_bar_web.dart';
