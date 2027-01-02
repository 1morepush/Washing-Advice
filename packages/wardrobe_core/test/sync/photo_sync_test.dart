/// The rules for moving photographs, without any photographs.
library;

import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  group('a picture is the same picture on every device', () {
    test('whichever storage wrote the URI', () {
      for (final uri in [
        'file:///data/user/0/com.example/files/images/abc-front-17.png',
        'file:///C:/Users/Some%20One/AppData/images/abc-front-17.png',
        'wa-image:abc-front-17',
        'wa-memory:abc-front-17',
        sharedPhotoUri('abc-front-17'),
      ]) {
        expect(photoNameIn(uri), 'abc-front-17', reason: uri);
      }
    });

    test('and nothing else is taken for one', () {
      for (final uri in [
        '',
        'https://example.com/abc.png',
        'data:image/png;base64,AAAA',
        'file:///images/abc.txt',
        'file:///images/..%2F..%2Fetc.png',
        'file:///images/.png',
        'wa-image:../../etc/passwd',
        'wa-image:a..b',
        'wa-image:a/b',
        r'wa-image:a%5Cb',
        'wa-image:.hidden',
        'wa-image:${'x' * 201}',
      ]) {
        expect(photoNameIn(uri), isNull, reason: uri);
      }
    });
  });

  group('what moves', () {
    PhotoMove move(
      String? local,
      String? remote, {
      String? agreed,
      bool cutout = false,
      String name = 'tee-front',
    }) =>
        photoMove(
          SharedPhoto(name: name, isCutout: cutout),
          local: local,
          remote: remote,
          agreed: agreed,
        );

    test('whatever one side lacks', () {
      expect(move('a', null), PhotoMove.upload);
      expect(move(null, 'a'), PhotoMove.download);
      expect(move('a', 'a'), PhotoMove.nothing);
      expect(move(null, null), PhotoMove.wait);
    });

    test('a file lost here is fetched again rather than forgotten there', () {
      expect(move(null, 'a', agreed: 'a'), PhotoMove.download);
    });

    test('an original here is never replaced', () {
      for (final agreed in [null, 'mine', 'other']) {
        expect(
          move('mine', 'theirs', agreed: agreed),
          PhotoMove.keepBoth,
          reason: 'agreed on $agreed',
        );
      }
    });

    test('a cutout made again on one device reaches the other', () {
      expect(
        move('new', 'old', agreed: 'old', cutout: true),
        PhotoMove.upload,
      );
      expect(
        move('old', 'new', agreed: 'old', cutout: true),
        PhotoMove.download,
      );
    });

    test('made again on both, one finished by hand is the one kept', () {
      expect(
        move('mine', 'theirs', agreed: 'old', cutout: true),
        PhotoMove.download,
      );
      expect(
        move(
          'mine',
          'theirs',
          agreed: 'old',
          cutout: true,
          name: 'tee-front-17-cutout-edited',
        ),
        PhotoMove.upload,
      );
    });
  });

  group('what a wardrobe shows', () {
    test('each picture once, and nothing of a deleted garment', () {
      final shared = _photo('wa-image:worn-1-1', role: PhotoRole.worn);
      final shown = SharedPhoto.shownBy([
        _item('a', [_photo('wa-image:a-front', cutout: 'wa-image:a-cut')]),
        _item('b', [shared]),
        _item('c', [shared]),
        _item(
          'gone',
          [_photo('wa-image:gone-front')],
          lifecycle: LifecycleState.removed,
        ),
      ]);

      expect(
        {for (final photo in shown) photo.name: photo.isCutout},
        {'a-front': false, 'a-cut': true, 'worn-1-1': false},
      );
      expect(shown, hasLength(3));
      expect(
        shown.last.owners,
        {const ItemId('b'), const ItemId('c')},
      );
    });
  });

  group('renaming', () {
    String toHere(String uri) => switch (photoNameIn(uri)) {
          final String name => 'wa-image:$name',
          null => uri,
        };

    test('keeps everything else about a photo', () {
      final item = _item('a', [
        _photo('file:///x/a-front.png', cutout: 'file:///x/a-cut.png'),
        _photo('https://example.com/elsewhere.jpg'),
      ]);

      final renamed = item.withPhotoUris(toHere).photos.photos;
      expect(renamed.first.uri, 'wa-image:a-front');
      expect(renamed.first.cutoutUri, 'wa-image:a-cut');
      expect(renamed.first.capturedAt, item.photos.photos.first.capturedAt);
      expect(renamed.last.uri, 'https://example.com/elsewhere.jpg');
    });

    test('one photo known by two devices\' paths becomes one', () {
      final item = _item('a', [
        _photo('file:///phone/a-front.png'),
        _photo('wa-image:a-front', cutout: 'wa-image:a-cut', primary: true),
      ]);

      final photo = item.withPhotoUris(toHere).photos.photos.single;
      expect(photo.cutoutUri, 'wa-image:a-cut');
      expect(photo.isPrimary, isTrue);
    });

    test('a garment already named for here is the same object', () {
      final item = _item('a', [_photo('wa-image:a-front')]);
      expect(identical(item.withPhotoUris(toHere), item), isTrue);
    });
  });

  group('merging choices about photos', () {
    final monday = DateTime.utc(2026, 8, 3);
    final tuesday = DateTime.utc(2026, 8, 4);

    void expectBothWays(
      WardrobeItem a,
      WardrobeItem b,
      void Function(PhotoSet photos) check,
    ) {
      final one = a.mergedWith(b).item;
      final other = b.mergedWith(a).item;
      expect(one.toJson(), other.toJson(), reason: 'the devices must agree');
      check(one.photos);
    }

    test('a cutout redone under a new name reaches the other device', () {
      expectBothWays(
        _item('a', [_photo('wa-image:f', cutout: 'wa-image:f-cutout')],
            updatedAt: monday),
        _item('a', [_photo('wa-image:f', cutout: 'wa-image:f-1-cutout')],
            updatedAt: tuesday),
        (photos) =>
            expect(photos.photos.single.cutoutUri, 'wa-image:f-1-cutout'),
      );
    });

    test('a hand-finished cutout survives an unrelated later edit', () {
      // The tablet logged a wear on Tuesday, never having seen Monday's mask.
      expectBothWays(
        _item('a', [_photo('wa-image:f', cutout: 'wa-image:f-cutout-edited')],
            updatedAt: monday),
        _item('a', [_photo('wa-image:f', cutout: 'wa-image:f-cutout')],
            updatedAt: tuesday),
        (photos) =>
            expect(photos.photos.single.cutoutUri, 'wa-image:f-cutout-edited'),
      );
    });

    test('a retaken photo is the one shown on both devices', () {
      final before = _photo('wa-image:old', primary: true, at: monday);
      for (final (retaken, edited) in [(monday, tuesday), (tuesday, monday)]) {
        expectBothWays(
          _item(
              'a',
              [
                _photo('wa-image:old', at: monday),
                _photo('wa-image:new', primary: true, at: tuesday),
              ],
              updatedAt: retaken),
          _item('a', [before], updatedAt: edited),
          (photos) {
            expect(photos.length, 2);
            expect(photos.displayPhoto!.uri, 'wa-image:new');
            expect(photos.photos.where((p) => p.isPrimary), hasLength(1));
          },
        );
      }
    });

    test('two edits in the same instant still settle', () {
      expectBothWays(
        _item('a', [_photo('wa-image:f', cutout: 'wa-image:f-1-cutout')],
            updatedAt: monday),
        _item('a', [_photo('wa-image:f', cutout: 'wa-image:f-2-cutout')],
            updatedAt: monday),
        (photos) => expect(photos.photos.single.hasCutout, isTrue),
      );
    });

    test('a deletion takes the photos with it', () {
      expectBothWays(
        _item('a', [_photo('wa-image:f')], updatedAt: tuesday),
        _item('a', [], updatedAt: monday, lifecycle: LifecycleState.removed),
        (photos) => expect(photos.isEmpty, isTrue),
      );
    });
  });
}

ItemPhoto _photo(
  String uri, {
  String? cutout,
  PhotoRole role = PhotoRole.front,
  bool primary = false,
  DateTime? at,
}) =>
    ItemPhoto(
      uri: uri,
      cutoutUri: cutout,
      role: role,
      capturedAt: at ?? DateTime.utc(2026, 8),
      isPrimary: primary,
    );

WardrobeItem _item(
  String id,
  List<ItemPhoto> photos, {
  LifecycleState lifecycle = LifecycleState.active,
  DateTime? updatedAt,
}) =>
    WardrobeItem(
      id: ItemId(id),
      name: id,
      lifecycle: lifecycle,
      type: Confident.fromUser(ItemType.tShirt),
      composition: Confident.fromUser(
        FabricComposition(const {Fiber.cotton: 100}),
      ),
      colors: Confident.fromUser(ColorPalette([ItemColor.fromHex('#FFFFFF')])),
      care: const CareProfile.unknown(),
      photos: PhotoSet(photos),
      addedAt: DateTime.utc(2026),
      updatedAt: updatedAt ?? DateTime.utc(2026, 8),
    );
