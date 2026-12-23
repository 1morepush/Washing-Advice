/// Keeps closed pages out of the browser's history.
///
/// go_router tells the browser about every change of page as a new one, closing
/// a page included. So opening a garment and tapping the app's Back left
/// "wardrobe, garment, wardrobe" behind, and the browser's own Back (the swipe
/// from the edge on an iPhone) reopened the garment that had just been closed.
///
/// This stands between the router and the browser and makes one change: when
/// pages have been closed, the browser is told to replace its current entry
/// instead of adding another. Everything else is go_router's own provider.
library;

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

class TidyHistory extends RouteInformationProvider {
  TidyHistory(this._inner) : _open = _pagesOver(_inner.value);

  final GoRouteInformationProvider _inner;

  /// How many pages were open over the current place when last told.
  int _open;

  /// The pages pushed over a place, as go_router writes them for the browser.
  static int _pagesOver(RouteInformation route) => switch (route.state) {
    {'imperativeMatches': final List<Object?> pages} => pages.length,
    _ => 0,
  };

  @override
  RouteInformation get value => _inner.value;

  @override
  void addListener(VoidCallback listener) => _inner.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => _inner.removeListener(listener);

  @override
  void routerReportsNewRouteInformation(
    RouteInformation routeInformation, {
    RouteInformationReportingType type = RouteInformationReportingType.none,
  }) {
    final open = _pagesOver(routeInformation);
    final closed = open < _open;
    _open = open;
    // A page the browser's Back closed is one it already knows is gone: the
    // provider has been told, and passes over a report that says nothing new.
    final known =
        _inner.value.uri == routeInformation.uri &&
        _pagesOver(_inner.value) == open;
    _inner.routerReportsNewRouteInformation(
      routeInformation,
      type: closed && !known && type == RouteInformationReportingType.none
          ? RouteInformationReportingType.neglect
          : type,
    );
  }
}
