/// The year in review, on screen and as a picture.
library;

import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/features/outfits/outfit_picture.dart';
import 'package:washing_advice/features/year/year_picture.dart';

import '../support/history_harness.dart';

void main() {
  Future<HistoryHarness> lived() async {
    final h = await HistoryHarness.create(now: DateTime(2026, 12, 23, 12));
    final tee = await h.addGarment(
      'tee',
      name: 'White tee',
      addedAt: DateTime(2025),
    );
    await h.wardrobe.save(
      tee.copyWith(
        purchase: const PurchaseInfo(
          priceMinorUnits: 2000,
          currencyCode: 'USD',
        ),
        usage: const UsageStats(timesWorn: 10),
      ),
    );
    await h.addGarment(
      'coat',
      name: 'Old coat',
      type: ItemType.coat,
      addedAt: DateTime(2025),
    );
    for (var day = 1; day <= 3; day++) {
      await h.wear('tee', DateTime(2026, 5, day, 9));
    }
    await h.wear('tee', DateTime(2025, 6, 1, 9));
    return h;
  }

  testWidgets('no history is invited, not summed to zero', (tester) async {
    final h = await HistoryHarness.create();
    await h.open(tester, location: '/year');
    expect(find.text('Nothing to look back on yet'), findsOneWidget);
  });

  testWidgets('the year, and the one before', (tester) async {
    final h = await lived();
    await h.open(tester, location: '/year', size: const Size(400, 1600));
    expect(
      find.text('3 wears of 1 garment, over 3 days you wrote down.'),
      findsOneWidget,
    );
    expect(find.text('3 times'), findsOneWidget);
    expect(find.text(r'$2.00 a wear so far'), findsOneWidget);
    expect(find.text('Not worn in 2026'), findsOneWidget);
    expect(find.text('Old coat'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '2025'));
    await tester.pumpAndSettle();
    expect(
      find.text('1 wear of 1 garment, over 1 day you wrote down.'),
      findsOneWidget,
    );
  });

  testWidgets('the card is drawn at its size, with or without a photo', (
    tester,
  ) async {
    final h = await lived();
    final review = reviewYear(
      2026,
      wears: await h.events.wears(),
      items: await h.wardrobe.query(const WardrobeQuery()),
      now: h.now,
    );
    expect(yearFacts(review).map((fact) => fact.$1), [
      'Most worn',
      'Best value',
      'Favorite color',
      'Forgotten',
    ]);
    await tester.runAsync(() async {
      final png = await drawYearPicture(review, images: h.images);
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      expect(
        (image.width, image.height),
        (outfitPictureWidth, outfitPictureHeight),
      );
      image.dispose();
    });
  });
}
