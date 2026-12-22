/// Photographs survive the things that go wrong around them.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/data/api/ai_gateway.dart';
import 'package:washing_advice/data/capture/image_capture_source.dart';
import 'package:washing_advice/features/scan/bulk_controller.dart';
import 'package:washing_advice/features/scan/save_button.dart';
import 'package:washing_advice/features/scan/scan_controller.dart';

class _Camera implements ImageCaptureSource {
  bool broken = false;

  @override
  Future<ScanImage?> capture() async => broken
      ? throw const CaptureFailure('No camera.', isRetryable: true)
      : const ScanImage(bytes: [1, 2, 3]);

  @override
  Future<List<ScanImage>> pickMultiple() async => [(await capture())!];
}

class _Asleep extends AiGateway {
  _Asleep() : super(baseUrl: Uri.parse('http://unused.test/'));

  int calls = 0;

  @override
  Future<GarmentScanResult> scanGarment(List<ScanImage> images) async {
    calls++;
    throw const ScanFailure('The server is asleep.');
  }
}

void main() {
  late _Camera camera;
  late _Asleep gateway;
  late ProviderContainer container;

  setUp(() {
    camera = _Camera();
    gateway = _Asleep();
    container = ProviderContainer(
      overrides: [
        wardrobeRepositoryProvider.overrideWithValue(
          InMemoryWardrobeRepository(),
        ),
        eventLogProvider.overrideWithValue(InMemoryEventLog()),
        imageCaptureProvider.overrideWithValue(camera),
        aiGatewayProvider.overrideWithValue(gateway),
      ],
    );
    addTearDown(container.dispose);
  });

  test('trying a failed scan again sends the same photos', () async {
    final scan = container.read(scanControllerProvider.notifier);
    await scan.capture();
    await scan.capture();
    await scan.scanCollected();
    expect(container.read(scanControllerProvider), isA<ScanError>());

    await scan.retry();
    expect(gateway.calls, 2);

    scan.backToPhotos();
    final state = container.read(scanControllerProvider);
    expect((state as ScanCollecting).shots, hasLength(2));
  });

  test('a camera that fails keeps the photos already taken', () async {
    final scan = container.read(scanControllerProvider.notifier);
    await scan.capture();
    camera.broken = true;
    await scan.capture();

    await scan.retry();
    expect(gateway.calls, 0);
    final state = container.read(scanControllerProvider);
    expect((state as ScanCollecting).shots, hasLength(1));
  });

  test('and does not cost a batch the garments before it', () async {
    final bulk = container.read(bulkControllerProvider.notifier);
    await bulk.capture();
    bulk.nextGarment();
    await bulk.capture();
    camera.broken = true;
    await bulk.capture();
    expect(container.read(bulkControllerProvider), isA<BulkFailed>());

    bulk.resume();
    final state = container.read(bulkControllerProvider);
    expect((state as BulkCollecting).garmentCount, 2);
  });

  testWidgets('saving says how far it is and cannot be started twice', (
    tester,
  ) async {
    final step = Completer<void>();
    var saves = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SaveButton(
            label: 'Save 40 garments',
            total: 40,
            icon: Icons.check,
            onSave: (progress) async {
              saves++;
              progress(2);
              await step.future;
            },
          ),
        ),
      ),
    );

    await tester.tap(find.byType(SaveButton));
    await tester.pump();
    expect(find.text('Saving 3 of 40…'), findsOneWidget);
    await tester.tap(find.byType(SaveButton));
    expect(saves, 1);

    step.complete();
    await tester.pump();
    expect(find.text('Save 40 garments'), findsOneWidget);
  });
}
