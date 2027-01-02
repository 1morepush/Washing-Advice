import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:washing_advice/widgets/app_shell.dart';

void main() {
  testWidgets('small widths keep the bottom navigation', (tester) async {
    var selected = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: ResponsiveDestinationNavigation(
            items: AppDestination.values,
            selected: 0,
            desktop: false,
            onSelected: (value) => selected = value,
          ),
        ),
      ),
    );

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    await tester.tap(find.text('Laundry'));
    expect(selected, AppDestination.laundry.index);
  });

  testWidgets('wide layouts use the destination rail', (tester) async {
    var selected = -1;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Row(
            children: [
              ResponsiveDestinationNavigation(
                items: AppDestination.values,
                selected: 0,
                desktop: true,
                onSelected: (value) => selected = value,
              ),
              const Expanded(child: Text('Work area')),
            ],
          ),
        ),
      ),
    );

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.text('Outfits'));
    expect(selected, AppDestination.outfits.index);
    expect(isDesktopShell(const Size(899, 900)), isFalse);
    expect(isDesktopShell(const Size(900, 900)), isTrue);
    // A large phone on its side.
    expect(isDesktopShell(const Size(932, 430)), isFalse);
  });
}
