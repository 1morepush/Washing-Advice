/// The outfit picture: a flat lay drawn on the phone, to save or send.
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';
import 'package:washing_advice/data/images/memory_image_store.dart';
import 'package:washing_advice/features/outfits/outfit_picture.dart';

import '../support/fixtures.dart';
import '../support/recording_photo_handover.dart';

void main() {
  final items = [
    confidentItem(id: 'top', name: 'Grey hoodie', type: ItemType.hoodie),
    confidentItem(
      id: 'jeans',
      name: 'Jeans',
      type: ItemType.jeans,
      hex: '#24395C',
    ),
    confidentItem(
      id: 'boots',
      name: 'Boots',
      type: ItemType.boots,
      hex: '#5A3A22',
    ),
  ];

  testWidgets('draws a 4:5 PNG, even with no photographs', (tester) async {
    final png = await tester.runAsync(
      () => drawOutfitPicture(
        items,
        images: MemoryImageStore(),
        title: 'Saturday',
      ),
    );
    expect(png, isNotNull);
    expect(png!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);

    final size = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(png);
      final frame = await codec.getNextFrame();
      return Size(frame.image.width.toDouble(), frame.image.height.toDouble());
    });
    expect(size, const Size(1080, 1350));
  });

  testWidgets('the sheet hands the picture over as a PNG', (tester) async {
    final handover = RecordingPhotoHandover();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          imageStoreProvider.overrideWithValue(MemoryImageStore()),
          photoHandoverProvider.overrideWithValue(handover),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: OutfitPictureSheet(items: items, title: 'Saturday best'),
          ),
        ),
      ),
    );
    // Drawing happens off the test's fake clock.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('save-outfit-picture')));
    await tester.pump();

    expect(handover.handed, hasLength(1));
    final photo = handover.handed.single.single;
    expect(photo.name, 'outfit-saturday-best.png');
    expect(photo.mimeType, 'image/png');
  });
}
