/// The layout of a desktop window: what goes side by side, what stays narrow,
/// and that none of it reaches a phone.
library;

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:washing_advice/main_demo.dart';
import 'package:washing_advice/features/wardrobe/widgets/item_card.dart';
import 'package:washing_advice/widgets/wide_layout.dart';

const _phone = Size(420, 900);
const _desktop = Size(1280, 800);

void _window(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _show(WidgetTester tester, Widget child) => tester.pumpWidget(
  MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

Widget _card(String name, {double height = 100}) =>
    SizedBox(key: ValueKey(name), height: height, child: Text(name));

Rect _at(WidgetTester tester, String name) =>
    tester.getRect(find.byKey(ValueKey(name)).first);

/// Every address in the router, with the demo's own ids filled in.
List<String> _routes() => [
  for (final match in RegExp(
    r"path:\s*'(/[^']*)'",
  ).allMatches(File('lib/core/router.dart').readAsStringSync()))
    match
        .group(1)!
        .replaceFirst('/listing/:id', '/listing/demo-listing-1')
        .replaceFirst(':id', 'demo-jumper'),
  '/laundry/worn',
  '/laundry/worn/photo',
];

GoRouter _router(WidgetTester tester) =>
    tester.widget<MaterialApp>(find.byType(MaterialApp)).routerConfig!
        as GoRouter;

Future<void> _settle(WidgetTester tester) async {
  // Not pumpAndSettle: some screens animate for as long as they are open.
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

Future<void> _openDemo(WidgetTester tester, Size size) async {
  _window(tester, size);
  await tester.pumpWidget((await tester.runAsync(buildDemo))!);
  await _settle(tester);
}

Future<void> _close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

void main() {
  setUpAll(() async {
    final nunito = FontLoader('Nunito');
    for (final weight in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      nunito.addFont(rootBundle.load('assets/fonts/Nunito-$weight.ttf'));
    }
    await nunito.load();
  });

  group('CardColumns', () {
    final cards = CardColumns(
      children: [_card('a', height: 300), _card('b'), _card('c')],
    );

    testWidgets('puts a card under the shortest column', (tester) async {
      _window(tester, const Size(1000, 800));
      await _show(tester, cards);

      expect(_at(tester, 'a').top, _at(tester, 'b').top);
      expect(_at(tester, 'b').left, greaterThan(_at(tester, 'a').right));
      expect(_at(tester, 'c').left, _at(tester, 'b').left);
      expect(_at(tester, 'c').top, _at(tester, 'b').bottom + 12);
    });

    testWidgets('is one column, full width, on a phone', (tester) async {
      _window(tester, _phone);
      await _show(tester, cards);

      for (final name in ['a', 'b', 'c']) {
        expect(_at(tester, name).left, 0);
        expect(_at(tester, name).width, _phone.width);
      }
      expect(_at(tester, 'b').top, _at(tester, 'a').bottom + 12);
      expect(_at(tester, 'c').top, _at(tester, 'b').bottom + 12);
    });

    testWidgets('has fewer columns for larger letters', (tester) async {
      _window(tester, const Size(1000, 800));
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: SingleChildScrollView(child: cards),
            ),
          ),
        ),
      );
      expect(_at(tester, 'b').left, _at(tester, 'a').left);
    });

    testWidgets('Tab finishes one card before the next', (tester) async {
      _window(tester, const Size(1000, 800));
      final order = <String>[];
      Widget button(String name) => TextButton(
        onPressed: () {},
        onFocusChange: (on) => on ? order.add(name) : null,
        child: Text(name),
      );
      await _show(
        tester,
        CardColumns(
          children: [
            Column(children: [button('a1'), button('a2')]),
            Column(children: [button('b1'), button('b2')]),
          ],
        ),
      );
      for (var i = 0; i < 4; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(order, ['a1', 'a2', 'b1', 'b2']);
    });
  });

  testWidgets('buttons are as wide as their words, and under the content', (
    tester,
  ) async {
    final page = MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => ActionPage(
            body: ListView(
              shrinkWrap: isWide(context),
              children: [_card('content')],
            ),
            actions: [
              ButtonGroup(
                children: [
                  FilledButton(onPressed: () {}, child: const Text('Save')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    final button = find.byType(FilledButton);

    _window(tester, _desktop);
    await tester.pumpWidget(page);
    expect(tester.getSize(button).width, lessThan(150));
    expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
    expect(tester.getTopLeft(button).dy, _at(tester, 'content').bottom);

    _window(tester, _phone);
    await tester.pumpAndSettle();
    expect(tester.getSize(button).width, _phone.width);
    expect(tester.getBottomLeft(button).dy, _phone.height);
  });

  for (final width in [1280.0, 1920.0]) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('every screen fits ${width.toInt()} px at text x$scale', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // Tall, so that what is below the fold is built and measured too.
        await _openDemo(tester, Size(width, 3000));
        for (final route in _routes()) {
          _router(tester).go(route);
          await _settle(tester);
          expect(tester.takeException(), isNull, reason: 'opening $route');
        }
        await _close(tester);
      });
    }
  }

  testWidgets('the places share one left edge', (tester) async {
    await _openDemo(tester, const Size(1920, 1080));
    final edges = <String, double>{};
    for (final (route, title) in [
      ('/', 'Wardrobe'),
      ('/today', 'Today'),
      ('/laundry', 'Laundry'),
      ('/outfits', 'Outfits'),
      ('/more', 'More'),
      ('/sell', 'Sell'),
    ]) {
      _router(tester).go(route);
      await _settle(tester);
      edges[title] = tester
          .getTopLeft(
            find.descendant(
              of: find.byType(AppBar).hitTestable(),
              matching: find.text(title),
            ),
          )
          .dx;
    }
    expect(edges.values.toSet(), hasLength(1), reason: '$edges');
    await _close(tester);
  });

  testWidgets('Add is in the header of a desktop window, and floats on a '
      'phone', (tester) async {
    await _openDemo(tester, _desktop);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('Add')),
      findsOneWidget,
    );

    _window(tester, _phone);
    await _settle(tester);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    await _close(tester);
  });

  testWidgets('the wardrobe\'s header and dialogs fit the narrowest desktop '
      'window at text x2', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openDemo(tester, const Size(900, 700));

    await tester.tap(find.byTooltip('Filter'));
    await _settle(tester);
    expect(find.byType(Dialog), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(find.byType(Dialog), findsNothing);

    await tester.tap(find.byTooltip('Add garments'));
    await _settle(tester);
    expect(find.text('One garment'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);

    await tester.longPress(find.byType(ItemCard).first);
    await _settle(tester);
    expect(find.text('1 selected'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _close(tester);
  });

  testWidgets('dragging the window narrow and back keeps what was typed', (
    tester,
  ) async {
    await _openDemo(tester, _desktop);
    _router(tester).go('/item/demo-jumper/edit');
    await _settle(tester);

    final name = find.widgetWithText(TextField, 'Name');
    final brand = find.widgetWithText(TextField, 'Brand');
    await tester.enterText(name, 'Sunday jumper');
    await tester.enterText(brand, 'Gran');

    for (final size in [_phone, _desktop]) {
      _window(tester, size);
      await _settle(tester);
      expect(tester.takeException(), isNull);
      expect(tester.widget<TextField>(name).controller!.text, 'Sunday jumper');
      expect(tester.widget<TextField>(brand).controller!.text, 'Gran');
    }
    // Side by side again: the fabric is level with the name, not under it.
    expect(
      tester.getTopLeft(find.text('Fabric')).dx,
      greaterThan(tester.getTopRight(name).dx),
    );
    await _close(tester);
  });
}
