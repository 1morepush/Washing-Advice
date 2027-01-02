import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:washing_advice/demo/demo_pictures.dart';
import 'package:washing_advice/main_demo.dart';

void main() {
  test('every garment in the demo has a photograph and a cutout', () {
    for (final item in demoWardrobe()) {
      final key = item.id.value.replaceFirst(RegExp(r'-\d+$'), '');
      expect(demoPictures, contains(key));
      expect(demoPictures, contains('$key-photo'));
    }
  });

  test('every picture in the demo is credited', () {
    final credits = File('../docs/DEMO_PHOTO_CREDITS.md').readAsStringSync();
    for (final key in demoPictures.keys) {
      expect(credits, contains('`${key.replaceFirst('-photo', '')}`'));
    }
  });

  // An import is all it would take to pack the pictures into the real app.
  test('only the demo imports the pictures', () {
    final importers = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File && file.path.endsWith('.dart'))
          if (RegExp(
            r'''^(import|export) .*(demo_pictures|main_demo)\.dart''',
            multiLine: true,
          ).hasMatch(file.readAsStringSync()))
            file.uri.pathSegments.last,
    ];
    expect(importers, ['main_demo.dart']);
    expect(
      File('pubspec.yaml').readAsStringSync(),
      isNot(contains('assets/demo')),
    );
  });
}
