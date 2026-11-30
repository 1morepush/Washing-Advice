/// Post on Depop: the photographs saved for Depop in one tap, and every box of
/// Depop's form set out to copy.
///
/// Nothing reaches Depop from here, so what is tested is what the person gets
/// to carry across — the photographs in the right order, the exact text on the
/// clipboard — and that saying it is posted is stored, through the editor's
/// working copy, so the editor's next save cannot undo it.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/data/photos/photo_handover_port.dart';
import 'package:washing_advice/features/sell/post/post_on_depop_screen.dart';

import '../../support/photos.dart';
import '../../support/recording_photo_handover.dart';
import 'listing_editor_harness.dart';

void main() {
  Future<Map<String, Uint8List>> pictures(
    WidgetTester tester,
    List<String> names,
  ) async {
    final stored = <String, Uint8List>{};
    await tester.runAsync(() async {
      for (final name in names) {
        stored[name] = await pngBytes(30, 40);
      }
    });
    return stored;
  }

  ListingPhoto photo(ListingShot shot) =>
      ListingPhoto(uri: 'wa-memory:${shot.name}', shot: shot);

  Future<EditorApp> openPost(
    WidgetTester tester, {
    Listing? listing,
    Map<String, Uint8List> storedImages = const {},
    RecordingPhotoHandover? photoHandover,
    Size size = tallScreen,
    double textScale = 1,
  }) async {
    final opened = listing ?? sampleListing(priceCents: 3000);
    final app = await openEditor(
      tester,
      listing: opened,
      storedImages: storedImages,
      photoHandover: photoHandover,
      size: size,
      textScale: textScale,
    );
    await tester.ensureVisible(find.text('Post on Depop'));
    await tester.tap(find.text('Post on Depop'));
    await tester.pumpAndSettle();
    return app;
  }

  testWidgets('opens from a draft and sets out the form in order', (
    tester,
  ) async {
    await openPost(tester);

    expect(find.text('Post on Depop'), findsOneWidget);
    final headings = [
      for (final label in [
        'Description',
        'Category',
        'Brand',
        'Condition',
        'Size',
        'Colour',
        'Price',
        'Shipping',
      ])
        tester.getTopLeft(find.text(label)).dy,
    ];
    expect(headings, orderedEquals([...headings]..sort()));
    expect(find.text(r'$30.00'), findsOneWidget);
    expect(find.text('Used - Excellent'), findsOneWidget);
  });

  testWidgets('copies each typed box, without what Depop already shows', (
    tester,
  ) async {
    await openPost(tester);
    final clipboard = ClipboardSpy(tester);

    await tester.tap(find.text('Copy price'));
    await tester.pump();
    expect(clipboard.text, '30');

    await tester.tap(find.text('Copy brand'));
    await tester.pump();
    expect(clipboard.text, 'Nike');

    await tester.tap(find.text('Copy description'));
    await tester.pump();
    expect(clipboard.text, startsWith('Nike vintage crewneck sweatshirt grey'));
    expect(find.byIcon(Icons.check_circle), findsNWidgets(3));
  });

  testWidgets('offers nothing to copy for a box Depop has a list for', (
    tester,
  ) async {
    await openPost(tester);

    expect(find.text('Copy condition'), findsNothing);
    expect(find.text('Copy size'), findsNothing);
    expect(find.text('Copy colour'), findsNothing);
    expect(find.text("Choose this from Depop's list."), findsWidgets);
  });

  testWidgets('names what is missing before Depop does', (tester) async {
    await openPost(tester, listing: sampleListing(condition: null));

    expect(
      find.textContaining('Still missing: Condition, Price.'),
      findsOneWidget,
    );
  });

  testWidgets('saves the photographs in the listing order, cover first', (
    tester,
  ) async {
    final app = await openPost(
      tester,
      listing: sampleListing(
        priceCents: 3000,
        photos: [
          photo(ListingShot.cover),
          photo(ListingShot.back),
          photo(ListingShot.brandTag),
        ],
      ),
      storedImages: await pictures(tester, ['cover', 'back', 'brandTag']),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save 3 photos to Photos'));
    await tester.pumpAndSettle();

    final handed = app.photos.handed.single;
    expect(
      [for (final photo in handed) photo.name],
      ['depop-01-cover.png', 'depop-02-back.png', 'depop-03-brandTag.png'],
    );
    expect(handed.every((photo) => photo.mimeType == 'image/png'), isTrue);
    expect(find.text('Save 3 photos to Photos again'), findsOneWidget);
  });

  testWidgets('says download where the browser cannot share files', (
    tester,
  ) async {
    await openPost(
      tester,
      listing: sampleListing(photos: [photo(ListingShot.cover)]),
      storedImages: await pictures(tester, ['cover']),
      photoHandover: RecordingPhotoHandover(sharesToPhotos: false),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    expect(find.text('Download photo'), findsOneWidget);
  });

  testWidgets('a closed share sheet is not counted as saved', (tester) async {
    await openPost(
      tester,
      listing: sampleListing(photos: [photo(ListingShot.cover)]),
      storedImages: await pictures(tester, ['cover']),
      photoHandover: RecordingPhotoHandover(
        answer: PhotoHandoverResult.cancelled,
      ),
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save photo to Photos'));
    await tester.pumpAndSettle();
    expect(find.text('Save photo to Photos'), findsOneWidget);
  });

  testWidgets('with no photographs, says to add them first', (tester) async {
    await openPost(tester);

    expect(
      find.textContaining('No photos on this listing yet'),
      findsOneWidget,
    );
  });

  testWidgets('opens Depop', (tester) async {
    final app = await openPost(tester);

    await tester.tap(find.text('Open Depop'));
    await tester.pump();
    expect(app.links.last, depopHome);
  });

  testWidgets("I've posted it goes back and marks it listed", (tester) async {
    final app = await openPost(tester);

    await tester.ensureVisible(find.byKey(const ValueKey('posted')));
    await tester.tap(find.byKey(const ValueKey('posted')));
    await tester.pumpAndSettle();

    expect(find.text('Listed today'), findsOneWidget);
    expect((await app.stored('draft-1'))!.status, ListingStatus.listed);

    // The editor's own next save keeps it listed.
    await tester.pump(const Duration(seconds: 2));
    expect((await app.stored('draft-1'))!.status, ListingStatus.listed);
  });

  testWidgets('keeps what was typed in the editor before it opened', (
    tester,
  ) async {
    final app = await openEditor(
      tester,
      listing: sampleListing(priceCents: 3000),
      size: tallScreen,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Title'),
      'Typed, then posted',
    );
    await tester.tap(find.text('Post on Depop'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Typed, then posted'), findsWidgets);
    expect((await app.stored('draft-1'))!.title, 'Typed, then posted');
  });

  testWidgets('opened on its own, posting marks it and opens the editor', (
    tester,
  ) async {
    final app = await openEditor(
      tester,
      listing: sampleListing(priceCents: 3000),
      location: '/listing/draft-1/post',
      size: tallScreen,
    );

    await tester.ensureVisible(find.byKey(const ValueKey('posted')));
    await tester.tap(find.byKey(const ValueKey('posted')));
    await tester.pumpAndSettle();

    expect(find.text('Listed today'), findsOneWidget);
    expect((await app.stored('draft-1'))!.status, ListingStatus.listed);
  });

  testWidgets('fits 320 wide at a large text size', (tester) async {
    await openPost(
      tester,
      listing: sampleListing(
        priceCents: 3000,
        shippingDiscountCents: 400,
        photos: [photo(ListingShot.cover), photo(ListingShot.back)],
      ),
      storedImages: await pictures(tester, ['cover', 'back']),
      size: const Size(320, 6000),
      textScale: 1.6,
    );
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();

    // A RenderFlex overflow fails the test by itself.
    expect(tester.takeException(), isNull);
    expect(find.text('Copy shipping discount'), findsOneWidget);
  });
}
