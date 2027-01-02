/// The published demo, pumped whole.
///
/// The other demo tests look at its parts. This one runs exactly what `main`
/// runs and opens every address the router knows, because the demo is where an
/// interviewer meets the app and a screen nobody thought to seed fails there
/// first. A screen that reached for the real database, the network or the
/// weather service would fail here too: in the demo each of those throws.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:washing_advice/demo/demo_banner.dart';
import 'package:washing_advice/main_demo.dart';

/// Every address in the router, with the demo's own ids filled in.
List<String> _routes() {
  final source = File('lib/core/router.dart').readAsStringSync();
  return [
    for (final match in RegExp(r"path:\s*'(/[^']*)'").allMatches(source))
      match
          .group(1)!
          .replaceFirst('/listing/:id', '/listing/demo-listing-1')
          .replaceFirst(':id', 'demo-jumper'),
    '/laundry/worn',
    '/laundry/worn/photo',
  ];
}

GoRouter _routerOf(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
        as GoRouter;

Future<void> _settle(WidgetTester tester) async {
  // Not pumpAndSettle: some screens animate for as long as they are open.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _open(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final demo = (await tester.runAsync(buildDemo))!;
  await tester.pumpWidget(demo);
  await _settle(tester);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  // Real letters: the test font's square ones are far wider than Nunito and
  // would report overflows at 320 px that nobody has.
  setUpAll(() async {
    final nunito = FontLoader('Nunito');
    for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      nunito.addFont(rootBundle.load('assets/fonts/Nunito-$weight.ttf'));
    }
    await nunito.load();
  });

  for (final size in const [Size(320, 640), Size(420, 900), Size(1280, 800)]) {
    testWidgets('every screen opens at ${size.width.toInt()} px', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await _open(tester, size);
      final routes = _routes();
      expect(routes.length, greaterThan(30));

      for (final route in routes) {
        _routerOf(tester).go(route);
        await _settle(tester);
        expect(tester.takeException(), isNull, reason: 'opening $route');
        expect(
          find.bySemanticsLabel(RegExp('sample wardrobe')),
          findsOneWidget,
          reason: 'the banner is read out on $route',
        );
      }
      await _close(tester);
      semantics.dispose();
    });
  }

  testWidgets('every stop on the tour leads somewhere', (tester) async {
    await _open(tester, const Size(420, 900));
    for (final stop in demoTourStops) {
      _routerOf(tester).go(stop.route);
      await _settle(tester);
      expect(
        _routerOf(tester).routerDelegate.currentConfiguration.uri.path,
        stop.route,
        reason: stop.title,
      );
      expect(find.textContaining('no longer exists'), findsNothing);
      expect(tester.takeException(), isNull, reason: stop.title);
    }
    await _close(tester);
  });

  testWidgets('Reset brings back the sample wardrobe and the settings', (
    tester,
  ) async {
    await _open(tester, const Size(420, 900));
    final blue = Theme.of(
      tester.element(find.text('Wardrobe').first),
    ).colorScheme.primary;

    _routerOf(tester).go('/settings');
    await _settle(tester);
    await tester.tap(find.bySemanticsLabel('Purple'));
    await _settle(tester);
    expect(
      Theme.of(tester.element(find.text('Settings').first)).colorScheme.primary,
      isNot(blue),
    );

    await tester.tap(find.text('Reset'));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await _settle(tester);

    expect(find.text('Settings'), findsNothing);
    expect(
      Theme.of(tester.element(find.text('Wardrobe').first)).colorScheme.primary,
      blue,
    );
    await _close(tester);
  });
}
