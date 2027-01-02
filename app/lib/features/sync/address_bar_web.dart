/// A browser's address bar, and whether there is one.
library;

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

void replaceAddress(String route) {
  try {
    final page = web.window.location;
    web.window.history.replaceState(
      // Flutter numbers its entries in here, and Back depends on it.
      web.window.history.state,
      '',
      '${page.pathname}${page.search}#$route',
    );
  } on Object {
    // A page inside a frame can be refused this. The code is still used.
  }
}

/// Whether this is a phone's browser tab and not the installed app, which keeps
/// a separate wardrobe: on an iPhone the two share nothing at all.
bool get isPhoneBrowserTab {
  final phone =
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;
  return phone && !web.window.matchMedia('(display-mode: standalone)').matches;
}
