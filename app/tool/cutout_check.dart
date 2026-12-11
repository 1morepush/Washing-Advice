// A page that makes one cutout in the browser and reports it, for checking
// on-device cutouts against the server's in a real browser.
//
//   tool/prepare_web_cutout.sh
//   flutter build web -t tool/cutout_check.dart --no-web-resources-cdn \
//     --output=build/cutout_check
//
// Serve the folder, put a photograph beside it as photo.jpg, and open it.
// When done it sets `window.cutoutCheck` to {ok, ms, coverage, png} (png as
// base64), which a Playwright script reads. Not part of the app.
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:washing_advice/data/cutout/on_device_cutout.dart';
import 'package:web/web.dart' as web;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    const Center(child: Text('cutout check', textDirection: TextDirection.ltr)),
  );

  final photo = await http.get(Uri.base.resolve('photo.jpg'));
  final watch = Stopwatch()..start();
  final png = await const PlatformOnDeviceCutter().cut(photo.bodyBytes);
  final first = watch.elapsedMilliseconds;
  watch.reset();
  await const PlatformOnDeviceCutter().cut(photo.bodyBytes);
  final second = watch.elapsedMilliseconds;

  web.window.setProperty(
    'cutoutCheck'.toJS,
    {
      'ok': png != null,
      'firstMs': first,
      'secondMs': second,
      'png': png == null ? null : base64Encode(png),
    }.jsify(),
  );
}
