/// "Should I buy this?": what it says, and that it saves nothing by itself.
library;

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/data/api/ai_gateway.dart';
import 'package:washing_advice/data/capture/image_capture_source.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/buy/buy_controller.dart';
import 'package:washing_advice/main.dart';

import '../support/fixtures.dart';
import '../support/photos.dart';

void main() {
  late InMemoryWardrobeRepository wardrobe;
  late List<http.Request> asked;
  late http.Response Function(http.Request) answer;

  const sweater = {
    'type': {'value': 'sweater', 'confidence': 0.9, 'source': 'aiInference'},
    'seasons': <String>[],
  };

  http.Response shop(Map<String, Object?> result) => http.Response(
    jsonEncode({
      'result': result,
      'diagnostics': {'stagesRun': <String>[], 'elapsedMs': 1},
    }),
    200,
  );

  setUp(() {
    wardrobe = InMemoryWardrobeRepository();
    asked = [];
    answer = (_) => shop({'status': 'notConfigured'});
  });

  Future<ProviderContainer> start({List<ScanImage> camera = const []}) async {
    SharedPreferences.setMockInitialValues({});
    final container = ProviderContainer(
      overrides: [
        settingsStoreProvider.overrideWithValue(
          SettingsStore(await SharedPreferences.getInstance()),
        ),
        wardrobeRepositoryProvider.overrideWithValue(wardrobe),
        outfitRepositoryProvider.overrideWithValue(InMemoryOutfitRepository()),
        eventLogProvider.overrideWithValue(InMemoryEventLog()),
        imageStoreProvider.overrideWithValue(MemoryImageStore()),
        imageCaptureProvider.overrideWithValue(FixedImageCaptureSource(camera)),
        aiGatewayProvider.overrideWithValue(
          AiGateway(
            baseUrl: Uri.parse('https://server.example/'),
            client: MockClient((request) async {
              asked.add(request);
              return answer(request);
            }),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    // Kept alive as the screen keeps it.
    container.listen(buyControllerProvider, (_, _) {});
    return container;
  }

  Future<BuyState> read(String link) async {
    final app = await start();
    await app.read(buyControllerProvider.notifier).readLink(link);
    return app.read(buyControllerProvider);
  }

  const link = 'https://shop.example/navy-wool-sweater';

  test("a shop's page becomes a priced draft", () async {
    answer = (_) => shop({
      'status': 'ok',
      'garment': sweater,
      'name': 'Crew sweater',
      'price': 49.9,
      'currency': 'USD',
    });
    final state = await read('Look! $link') as BuyConsidering;

    expect(asked.single.url.path, '/v1/shop/read');
    expect(jsonDecode(asked.single.body), {'url': link});
    expect(state.guessed, isFalse);
    expect(state.draft.name, 'Crew sweater');
    expect(state.draft.purchase!.priceMinorUnits, 4990);
    expect(state.draft.purchase!.retailer, 'shop.example');
  });

  test('without the page the link itself is read, and says so', () async {
    for (final response in [
      shop({'status': 'notConfigured'}),
      // A server from before this existed.
      http.Response('{"detail":"Not Found"}', 404),
      http.Response('oops', 200),
      shop({'status': 'ok'}),
    ]) {
      answer = (_) => response;
      final state = await read(link) as BuyConsidering;
      expect(state.guessed, isTrue);
      expect(state.draft.type.value, ItemType.sweater);
      expect(
        ColorFamily.of(state.draft.colors.value.dominant!),
        ColorFamily.navy,
      );
    }
  });

  test('a link that says nothing suggests a screenshot', () async {
    final state = await read('https://shop.example/dp/123') as BuyFailed;
    expect(state.message, contains('screenshot'));
  });

  test('text that is no link is never sent', () async {
    expect(await read('a red dress'), isA<BuyFailed>());
    expect(asked, isEmpty);
  });

  testWidgets('answers, takes corrections, and saves only when bought', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final photo = (await tester.runAsync(() => pngBytes(8, 8)))!;
    answer = (request) => request.url.path.endsWith('scan/garment')
        ? shop(sweater)
        : http.Response('', 404);
    final app = await start(
      camera: [ScanImage(bytes: photo, mimeType: 'image/png')],
    );
    await wardrobe.save(
      confidentItem(
        id: 'jeans',
        name: 'Black jeans',
        type: ItemType.jeans,
        hex: '#1A1A1A',
      ),
    );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: app,
        child: const WashingAdviceApp(initialLocation: '/buy'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();

    expect(find.text('1 outfit with clothes you own'), findsOneWidget);
    expect(find.text('Nothing like it, and no other sweater'), findsOneWidget);
    expect((await wardrobe.query(const WardrobeQuery())).length, 1);

    // Really a pair of socks: no outfits, and the answer follows.
    app.read(buyControllerProvider.notifier).setType(ItemType.socks);
    await tester.pumpAndSettle();
    expect(find.text('What would you wear it with?'), findsNothing);

    await tester.tap(find.text('I bought it, add it'));
    await tester.pumpAndSettle();
    expect((await wardrobe.query(const WardrobeQuery())).length, 2);
    await tester.pump(const Duration(seconds: 10));
  });
}
