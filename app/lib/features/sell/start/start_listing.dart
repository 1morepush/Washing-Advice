/// Getting from a task screen to the listing it made.
///
/// **No route here does work when it is entered.** A route that asks a server
/// for something and then replaces itself is a trap on the web and in a home
/// screen app: the browser's Back returns to it, it runs again, finds what it
/// made, and replaces itself again, and the person goes round. So the work is
/// done by the screen the person is already on, and the listing is pushed once
/// when it is ready.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// Where a finished task leaves the person: on Sell, with [location] on top.
///
/// A task screen (New listing) that has done its job is
/// popped, so history Back from [location] is Sell and not a screen that has
/// nothing left to do. Opened directly, with nothing beneath it to pop to, Sell
/// is put beneath it instead.
///
/// `pushReplacement` is not used because on the web it adds a history entry
/// rather than replacing one, which leaves the finished screen one Back away.
void leaveTaskFor(BuildContext context, String location) {
  unawaited(
    _leaveTask(GoRouter.of(context), Navigator.of(context).canPop(), location),
  );
}

Future<void> _leaveTask(GoRouter router, bool canPop, String location) async {
  if (canPop) {
    router.pop();
    // A frame, so the address bar has been told about Sell before the listing
    // is pushed. Pushed in the same breath, the browser is told only about the
    // listing, and its history keeps the screen that was just left.
    await WidgetsBinding.instance.endOfFrame;
  } else {
    router.go('/sell');
    await WidgetsBinding.instance.endOfFrame;
  }
  unawaited(router.push<void>(location));
}
