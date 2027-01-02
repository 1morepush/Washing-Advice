/// How large a garment is drawn once it has been opened.
///
/// The complaint this holds off: a garment tapped in the wardrobe opened a page
/// that showed it at about the size of the tile that was tapped, whatever the
/// window, because its picture was a fixed 176dp square and most of that was
/// the cutout's own empty margin.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/core/theme.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/wardrobe/item_detail_screen.dart';
import 'package:washing_advice/widgets/garment_glyph.dart';
import 'package:washing_advice/widgets/item_thumbnail.dart';
import 'package:washing_advice/widgets/photo_viewer.dart';
import 'package:washing_advice/widgets/stored_image.dart';
import 'package:washing_advice/widgets/trimmed_image.dart';

import '../support/fixtures.dart';
import '../support/photos.dart';

/// The frame of a cutout and the garment in it: 30% of the width, 40% of the
/// height, off centre.
const _frame = Size(600, 800);
const _garment = Rect.fromLTWH(120, 400, 180, 320);

Future<Uint8List> _cutoutPng() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(_garment, Paint()..color = const Color(0xFF224466));
  final image = await recorder.endRecording().toImage(
    _frame.width.toInt(),
    _frame.height.toInt(),
  );
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  late MemoryImageStore store;
  late InMemoryWardrobeRepository repository;

  setUp(() {
    store = MemoryImageStore();
    repository = InMemoryWardrobeRepository();
  });

  final base = confidentItem(id: 'a', name: 'Blue jumper');

  /// [base] with [count] photographs, each with the off-centre cutout.
  Future<WardrobeItem> withCutout(WidgetTester tester, {int count = 1}) async {
    final item = await photographed(
      tester,
      store,
      base,
      roles: [
        PhotoRole.front,
        PhotoRole.back,
        PhotoRole.detail,
      ].sublist(0, count),
    );
    final cutout = (await tester.runAsync(
      () async => store.save(await _cutoutPng(), name: 'cutout'),
    ))!;
    return item.copyWith(
      photos: PhotoSet([
        for (final photo in item.photos.photos)
          ItemPhoto(
            uri: photo.uri,
            cutoutUri: cutout,
            role: photo.role,
            capturedAt: photo.capturedAt,
          ),
      ]),
    );
  }

  Future<void> open(
    WidgetTester tester,
    WardrobeItem item, {
    required Size size,
    double textScale = 1,
    ThemeData? theme,
    String location = '/item/a',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await repository.save(item);
    final router = GoRouter(
      initialLocation: location,
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SizedBox()),
        GoRoute(
          path: '/item/:id',
          builder: (_, _) => const ItemDetailScreen(id: ItemId('a')),
        ),
        GoRoute(
          path: '/photo/:id',
          pageBuilder: (context, state) => photoViewerPage(
            context,
            state,
            const PhotoViewerScreen(id: ItemId('a')),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          wardrobeRepositoryProvider.overrideWithValue(repository),
          eventLogProvider.overrideWithValue(InMemoryEventLog()),
          imageStoreProvider.overrideWithValue(store),
        ],
        child: MaterialApp.router(
          theme: theme,
          routerConfig: router,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
        ),
      ),
    );
    await settleImages(tester);
    // Once more: it is measured after it has loaded, and then grows into place.
    await settleImages(tester);
  }

  /// Where the garment itself is on screen, its empty frame left out.
  Rect garmentOnScreen(WidgetTester tester, Finder within) {
    final picture = tester.getRect(
      find.descendant(of: within, matching: find.byType(RawImage)),
    );
    final scale = picture.width / _frame.width;
    return Rect.fromLTWH(
      picture.left + _garment.left * scale,
      picture.top + _garment.top * scale,
      _garment.width * scale,
      _garment.height * scale,
    );
  }

  final tile = find.byType(ItemThumbnail);

  for (final (size, atLeast) in [
    (const Size(420, 900), 330.0),
    (const Size(1280, 800), 600.0),
    (const Size(1920, 1080), 850.0),
  ]) {
    testWidgets('at ${size.width.toInt()} wide the garment is large', (
      tester,
    ) async {
      await open(tester, await withCutout(tester), size: size);

      final garment = garmentOnScreen(tester, tile);
      expect(garment.height, greaterThan(atLeast));
      // All of it, in the middle of its tile.
      final around = tester.getRect(tile);
      expect(around.contains(garment.topLeft), isTrue);
      expect(around.contains(garment.bottomRight), isTrue);
      expect(garment.center.dx, moreOrLessEquals(around.center.dx, epsilon: 4));
      expect(garment.center.dy, moreOrLessEquals(around.center.dy, epsilon: 4));
    });
  }

  testWidgets('a wide window puts the details beside the picture', (
    tester,
  ) async {
    await open(tester, await withCutout(tester), size: const Size(1280, 800));
    final name = tester.getRect(find.text('Blue jumper'));
    final picture = tester.getRect(find.byType(EnlargeOnTap));
    expect(name.left, greaterThan(picture.right));
    expect(name.top, lessThan(picture.center.dy));
  });

  testWidgets('the wheel over the picture scrolls the details', (tester) async {
    await open(tester, await withCutout(tester), size: const Size(1280, 800));
    final before = tester.getTopLeft(find.text('Blue jumper')).dy;
    final picture = find.byType(EnlargeOnTap);
    final pointer = TestPointer(1, PointerDeviceKind.mouse)
      ..hover(tester.getCenter(picture));
    await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Blue jumper')).dy, before - 100);
  });

  testWidgets('all of the tile opens the viewer, not only the garment', (
    tester,
  ) async {
    await open(tester, await withCutout(tester), size: const Size(420, 900));
    await tester.tapAt(
      tester.getTopLeft(find.byType(EnlargeOnTap)) + const Offset(6, 6),
    );
    await settleImages(tester);
    expect(find.byType(PhotoViewerScreen), findsOneWidget);
  });

  testWidgets('a small picture is enlarged, but not without end', (
    tester,
  ) async {
    final item = await photographed(tester, store, base, shape: (60, 80));
    await open(tester, item, size: const Size(1920, 1080));
    final picture = tester.getSize(
      find.descendant(of: tile, matching: find.byType(RawImage)),
    );
    expect(picture, const Size(60, 80) * TrimmedImage.maxUpscale);
  });

  group('at 320dp and text scale 2, nothing overflows', () {
    for (final (mode, theme) in [
      ('light', AppTheme.light),
      ('dark', AppTheme.dark),
    ]) {
      testWidgets('with three photos, in $mode', (tester) async {
        await open(
          tester,
          await withCutout(tester, count: 3),
          size: const Size(320, 640),
          textScale: 2,
          theme: theme(),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('3 photos'), findsOneWidget);
        expect(garmentOnScreen(tester, tile).height, greaterThan(220));
      });
    }
  });

  testWidgets('the wide page holds at text scale 2 in a short window', (
    tester,
  ) async {
    await open(
      tester,
      await withCutout(tester, count: 3),
      size: const Size(844, 390),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    expect(find.text('See all 3 photos'), findsOneWidget);
  });

  testWidgets('a garment with no photo is drawn as large', (tester) async {
    await open(tester, base, size: const Size(1280, 800));
    expect(
      tester.getSize(find.byType(GarmentGlyph)).shortestSide,
      greaterThan(450),
    );
  });

  testWidgets('the viewer fills the window with a cutout it falls back to', (
    tester,
  ) async {
    final item = await withCutout(tester);
    await tester.runAsync(() => store.delete(item.photos.photos.single.uri));
    await open(tester, item, size: const Size(1280, 800), location: '/photo/a');
    final viewer = find.byType(InteractiveViewer);
    expect(
      garmentOnScreen(tester, viewer).height,
      greaterThan(tester.getSize(viewer).height * 0.9),
    );
  });

  testWidgets('a list tile still draws the whole frame', (tester) async {
    final item = await withCutout(tester);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [imageStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          home: Center(child: ItemThumbnail(item: item, size: 200)),
        ),
      ),
    );
    await settleImages(tester);
    expect(find.byType(TrimmedImage), findsNothing);
    expect(tester.getSize(find.byType(RawImage)), const Size.square(176));
  });

  testWidgets('a landscape photo in a wide box is decoded as wide as it is '
      'drawn', (tester) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final item = await photographed(tester, store, base, shape: (1600, 800));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [imageStoreProvider.overrideWithValue(store)],
        child: MaterialApp(
          home: Center(
            child: SizedBox(
              width: 600,
              height: 300,
              child: StoredImage(
                uri: item.photos.photos.single.uri,
                fit: BoxFit.contain,
                fallback: const SizedBox(),
              ),
            ),
          ),
        ),
      ),
    );
    await settleImages(tester);
    final image = tester.widget<RawImage>(find.byType(RawImage)).image!;
    expect(image.width, 600);
  });

  testWidgets('an empty picture is measured as the whole of itself', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder);
      final image = await recorder.endRecording().toImage(40, 30);
      expect(await visiblePart(image), const Rect.fromLTWH(0, 0, 40, 30));
    });
  });
}
