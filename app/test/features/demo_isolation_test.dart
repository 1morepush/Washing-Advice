/// Tests proving the demo stays isolated, fresh, and free of network calls.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/demo_mode.dart';
import 'package:washing_advice/core/link_opener.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/data/api/ai_gateway.dart';
import 'package:washing_advice/demo/demo_banner.dart';
import 'package:washing_advice/features/settings/update_section.dart';
import 'package:washing_advice/main_demo.dart';

class _RecordingLinkOpener implements LinkOpener {
  final List<Uri> opened = [];

  @override
  Future<bool> open(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

void main() {
  test('demoWardrobe dates items relative to now, not a stale fixed date', () {
    final anchor = DateTime(2028, 3, 15, 10);
    final items = demoWardrobe(now: anchor);
    final jumper = items.firstWhere((i) => i.id.value == 'demo-jumper');
    final tee = items.firstWhere((i) => i.id.value == 'demo-tee');

    expect(jumper.updatedAt, DateTime(2028, 3, 15, 9));
    expect(tee.usage.lastWornAt, DateTime(2028, 3, 12, 9));
    expect(jumper.condition.observations.first.observedAt, anchor);
  });

  group('demo gateway overrides every backend call', () {
    final gateway = demoGateway();
    final photo = ScanImage(bytes: [1, 2, 3]);

    testWidgets('health reports demo mode without hitting a server', (
      tester,
    ) async {
      final result = await gateway.health();
      expect(result.reachable, isTrue);
      expect(result.status, 'ok');
      expect(result.problem, contains('Demo mode'));
    });

    testWidgets('cutoutAttempt returns null without calling ONNX or HTTP', (
      tester,
    ) async {
      final pending = gateway.cutoutAttempt(photo);
      await tester.pump(const Duration(milliseconds: 200));
      final result = await pending;
      expect(result.bytes, isNull);
      expect(result.retryAfter, isNull);
    });

    test('identifyWasher and identifyDryer refuse honestly', () async {
      await expectLater(
        gateway.identifyWasher(brand: 'Bosch', model: 'WAV28'),
        throwsA(
          isA<ScanFailure>().having((e) => e.isRetryable, 'retry', false),
        ),
      );
      await expectLater(
        gateway.identifyDryer(brand: 'Bosch', model: 'WTX87'),
        throwsA(
          isA<ScanFailure>().having((e) => e.isRetryable, 'retry', false),
        ),
      );
    });

    testWidgets('readCondition returns a canned pilling observation', (
      tester,
    ) async {
      final pending = gateway.readCondition(
        images: [photo],
        garment: 'Charcoal merino jumper',
      );
      await tester.pump(const Duration(seconds: 1));
      final observed = await pending;
      expect(observed, hasLength(1));
      expect(observed.first.type, WearType.pilling);
    });

    testWidgets('proposeOutfits returns vetted items from the demo wardrobe', (
      tester,
    ) async {
      final wardrobe = demoWardrobe();
      final pending = gateway.proposeOutfits(
        wardrobe: wardrobe,
        occasion: 'Casual',
        suggestGaps: true,
      );
      await tester.pump(const Duration(seconds: 1));
      final answer = await pending;
      final knownIds = {for (final item in wardrobe) item.id};

      expect(answer.outfits, isNotEmpty);
      for (final outfit in answer.outfits) {
        expect(outfit.itemIds, everyElement(isIn(knownIds)));
      }
      expect(answer.pieces, hasLength(1));
      expect(answer.pieces.first.pairsWithIds, everyElement(isIn(knownIds)));
    });

    testWidgets('askQuestion answers locally using sample wardrobe facts', (
      tester,
    ) async {
      final wardrobe = demoWardrobe();
      final pending = gateway.askQuestion(
        question: 'Can I tumble dry the wool jumper?',
        wardrobe: wardrobe,
      );
      await tester.pump(const Duration(seconds: 1));
      final reply = await pending;
      expect(reply, contains('Demo reply'));
      expect(reply, contains('jumper'));
    });
  });

  testWidgets('UpdateSection is disabled in demo mode', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [isDemoModeProvider.overrideWithValue(true)],
        child: const MaterialApp(home: Scaffold(body: UpdateSection())),
      ),
    );

    expect(find.text('Check for updates'), findsNothing);
    expect(find.textContaining('Disabled in the demo'), findsOneWidget);
  });

  testWidgets('DemoBanner fits at 320px and wires tour, source, and reset', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final links = _RecordingLinkOpener();
    var toured = false;
    var dismissed = false;
    var reset = false;
    String? jumped;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [linkOpenerProvider.overrideWithValue(links)],
        child: MaterialApp(
          home: Scaffold(
            body: DemoBanner(
              showTourStrip: true,
              onDismissTourStrip: () => dismissed = true,
              onOpenTour: () => toured = true,
              onReset: () => reset = true,
              onNavigate: (route) => jumped = route,
            ),
          ),
        ),
      ),
    );

    expect(
      find.text('Demo: sample wardrobe, resets on reload'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Tour'));
    expect(toured, isTrue);

    await tester.tap(find.text('Source'));
    expect(links.opened, [demoSourceUrl]);

    await tester.tap(find.text('Reset'));
    expect(reset, isTrue);

    await tester.tap(find.text('Laundry'));
    expect(dismissed, isTrue);
    expect(jumped, '/laundry');
  });

  testWidgets('DemoTourOverlay lists stops and navigates when tapped', (
    tester,
  ) async {
    var closed = false;
    var reset = false;
    String? route;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DemoTourOverlay(
            onClose: () => closed = true,
            onNavigate: (r) => route = r,
            onReset: () => reset = true,
          ),
        ),
      ),
    );

    expect(find.text('Things to try in the demo'), findsOneWidget);
    await tester.tap(find.text('Wardrobe & label status'));
    expect(closed, isTrue);
    expect(route, '/');

    expect(reset, isFalse);
  });
}
