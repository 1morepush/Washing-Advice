/// The shell in a desktop window: the rail, and what the keyboard does.
///
/// Through the real router, because what can go wrong is in between: a shortcut
/// is heard only by something above whatever has the focus.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/router.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';

import '../support/fixtures.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    Size size = const Size(1280, 800),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repository = InMemoryWardrobeRepository();
    for (var i = 0; i < 3; i++) {
      await repository.save(confidentItem(id: 'item-$i', name: 'Tee $i'));
    }
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wardrobeRepositoryProvider.overrideWithValue(repository),
          eventLogProvider.overrideWithValue(InMemoryEventLog()),
          imageStoreProvider.overrideWithValue(MemoryImageStore()),
        ],
        child: MaterialApp.router(routerConfig: buildRouter()),
      ),
    );
    await tester.pumpAndSettle();
  }

  int place(WidgetTester tester) =>
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex!;

  Future<void> ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
    await tester.sendKeyEvent(key);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
    await tester.pumpAndSettle();
  }

  testWidgets('a wide window has the rail and no bar', (tester) async {
    await pump(tester);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('a phone on its side keeps its bar', (tester) async {
    await pump(tester, size: const Size(932, 430));
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
  });

  testWidgets('a short window with large text does not overflow', (
    tester,
  ) async {
    await pump(tester, size: const Size(900, 500), textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the numbers go to the places, and Escape comes back', (
    tester,
  ) async {
    await pump(tester);
    await ctrl(tester, LogicalKeyboardKey.digit3);
    expect(place(tester), 2);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(place(tester), 0);
  });

  testWidgets('Ctrl+F finds the search from anywhere, and Escape leaves it', (
    tester,
  ) async {
    await pump(tester);
    await ctrl(tester, LogicalKeyboardKey.digit3);
    await ctrl(tester, LogicalKeyboardKey.keyF);
    expect(place(tester), 0);
    final field = tester.widget<EditableText>(find.byType(EditableText));
    expect(field.focusNode.hasFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(field.focusNode.hasFocus, isFalse);

    // And the keyboard still works once it has.
    await ctrl(tester, LogicalKeyboardKey.digit3);
    expect(place(tester), 2);
  });

  testWidgets('Escape puts picked garments down', (tester) async {
    await pump(tester);
    await tester.longPress(find.text('Tee 0'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsNothing);
  });
}
