/// Old cutouts, and the two ways out of them: the Wardrobe's offer to redo the
/// lot, and "Cut out again" on one garment.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/settings.dart';
import 'package:washing_advice/data/api/ai_gateway.dart';
import 'package:washing_advice/data/images/image_store.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/wardrobe/item_detail_screen.dart';
import 'package:washing_advice/features/wardrobe/recut_card.dart';

import '../support/fixtures.dart';

void main() {
  late InMemoryWardrobeRepository repository;
  late MemoryImageStore images;
  late _Gateway gateway;
  late SettingsStore settings;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    settings = SettingsStore(await SharedPreferences.getInstance());
    repository = InMemoryWardrobeRepository();
    images = MemoryImageStore();
    gateway = _Gateway();
  });

  Future<WardrobeItem> garment(
    String id, {
    DateTime? taken,
    bool edited = false,
    bool worn = false,
  }) async {
    final at = taken ?? DateTime.utc(2026, 9, 1);
    final photo = ItemPhoto(
      uri: await images.save(Uint8List.fromList([1, 2]), name: '$id-front'),
      role: PhotoRole.front,
      capturedAt: at,
    );
    final cutout = await images.save(
      Uint8List.fromList([5]),
      name: cutoutNameFor(ItemId(id), photo, edited: edited),
    );
    final item = confidentItem(id: id, name: 'Garment $id').copyWith(
      photos: PhotoSet([
        photo.copyWith(cutoutUri: cutout),
        if (worn) ItemPhoto(uri: 'x', role: PhotoRole.worn, capturedAt: at),
      ]),
    );
    await repository.save(item);
    return item;
  }

  Future<void> pump(WidgetTester tester, Widget child) async {
    tester.view.physicalSize = const Size(430, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wardrobeRepositoryProvider.overrideWithValue(repository),
          eventLogProvider.overrideWithValue(InMemoryEventLog()),
          imageStoreProvider.overrideWithValue(images),
          aiGatewayProvider.overrideWithValue(gateway),
          settingsStoreProvider.overrideWithValue(settings),
        ],
        child: MaterialApp(home: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<List<int>?> cutoutOf(String id) async => images.read(
    (await repository.byId(ItemId(id)))!.photos.displayPhoto!.cutoutUri!,
  );

  group('the offer', () {
    const card = Scaffold(body: SingleChildScrollView(child: RecutCard()));

    test(
      'counts only automatic cutouts from before the current remover',
      () async {
        expect(hasOldCutout(await garment('old')), isTrue);
        expect(hasOldCutout(await garment('new', taken: recutBefore)), isFalse);
        expect(hasOldCutout(await garment('mine', edited: true)), isFalse);
        expect(hasOldCutout(await garment('worn', worn: true)), isFalse);
        expect(hasOldCutout(confidentItem(id: 'none', name: 'None')), isFalse);
      },
    );

    testWidgets('re-cuts them in one tap, reports, and does not come back', (
      tester,
    ) async {
      await garment('a');
      await garment('mine', edited: true);
      await pump(tester, card);

      expect(find.textContaining('One picture was cut out'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('recut')));
      await tester.pumpAndSettle();

      expect(find.textContaining('1 cutout redone'), findsOneWidget);
      expect(await cutoutOf('a'), [7, 7, 7]);
      expect(await cutoutOf('mine'), [5]);

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('Cleaner cutouts'), findsNothing);
      expect(settings.recutOfferClosed, isTrue);
    });

    testWidgets('stands when nothing could be re-cut', (tester) async {
      gateway.answer = null;
      await garment('a');
      await pump(tester, card);

      await tester.tap(find.byKey(const ValueKey('recut')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('recut')), findsOneWidget);
      expect(settings.recutOfferClosed, isFalse);
    });

    testWidgets('"No thanks" is remembered', (tester) async {
      await garment('a');
      await pump(tester, card);

      await tester.tap(find.text('No thanks'));
      await tester.pumpAndSettle();

      expect(find.text('Cleaner cutouts'), findsNothing);
      expect(settings.recutOfferClosed, isTrue);
      expect(gateway.calls, 0);
    });
  });

  group('one garment', () {
    Future<void> open(WidgetTester tester, String id) =>
        pump(tester, ItemDetailScreen(id: ItemId(id)));

    testWidgets('can be cut out again when it already has a cutout', (
      tester,
    ) async {
      await garment('a');
      await open(tester, 'a');

      await tester.tap(find.text('Cut out again'));
      await tester.pumpAndSettle();

      expect(await cutoutOf('a'), [7, 7, 7]);
      expect(find.text('Cut out again'), findsNothing);
    });

    testWidgets('asks before replacing one edited by hand', (tester) async {
      await garment('a', edited: true);
      await open(tester, 'a');

      await tester.tap(find.text('Cut out again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep mine'));
      await tester.pumpAndSettle();
      expect(gateway.calls, 0);
      expect(await cutoutOf('a'), [5]);

      await tester.tap(find.text('Cut out again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Replace'));
      await tester.pumpAndSettle();
      expect(await cutoutOf('a'), [7, 7, 7]);
    });

    testWidgets('is not offered for one added from a worn photo', (
      tester,
    ) async {
      await garment('a', worn: true);
      await open(tester, 'a');

      expect(find.text('Cut out again'), findsNothing);
      expect(find.text('Tidy by hand'), findsOneWidget);
    });
  });
}

class _Gateway extends AiGateway {
  _Gateway() : super(baseUrl: Uri.parse('http://unused.test/'));

  Uint8List? answer = Uint8List.fromList([7, 7, 7]);
  int calls = 0;

  @override
  Future<({Uint8List? bytes, Duration? retryAfter})> cutoutAttempt(
    ScanImage image,
  ) async {
    calls++;
    return (bytes: answer, retryAfter: null);
  }
}
