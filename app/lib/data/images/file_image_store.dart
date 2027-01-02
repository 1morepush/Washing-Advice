/// The on-device image store.
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'image_store.dart';

class FileImageStore
    implements ImageStore, FileBackedImageStore, NamedImageStore {
  FileImageStore._(this._directory);

  /// Opens a store over a directory chosen by the caller.
  ///
  /// Exists so the shared contract suite can run against this implementation
  /// as well as the other two. [open] needs a platform channel and a real app
  /// directory; the behaviour being tested needs neither, and an
  /// implementation excluded from the contract is one free to drift from it.
  @visibleForTesting
  static FileImageStore inDirectory(Directory directory) {
    directory.createSync(recursive: true);
    return FileImageStore._(directory);
  }

  /// Opens the store, creating its directory.
  ///
  /// Under the *support* directory rather than documents or cache: these files
  /// are not user documents to be browsed, and they are not disposable either
  /// — the OS may evict a cache directory at any time, which would silently
  /// empty someone's wardrobe of its pictures.
  static Future<FileImageStore> open() async {
    final base = await getApplicationSupportDirectory();
    final directory = Directory(p.join(base.path, 'images'));
    await directory.create(recursive: true);
    return FileImageStore._(directory);
  }

  final Directory _directory;

  /// Written beside the real file and then moved over it, so that an app killed
  /// halfway leaves the old picture, or none, and never the top half of a new
  /// one. A half-written photograph would look present to everything that
  /// checks, and sync would take it for the real one.
  @override
  Future<String> save(Uint8List bytes, {required String name}) async {
    final file = _named(name);
    final partial = File('${file.path}.part');
    await partial.writeAsBytes(bytes, flush: true);
    try {
      await partial.rename(file.path);
    } on FileSystemException {
      // Windows refuses to move over a file somebody is reading. Writing into
      // it still works, and is what this did for every save before.
      await file.writeAsBytes(bytes, flush: true);
      await partial.delete();
    }
    return uriFor(name);
  }

  @override
  String uriFor(String name) => _named(name).uri.toString();

  @override
  Future<String?> stampOf(String uri) async {
    final file = _fileFor(uri);
    if (file == null) return null;
    final stat = await file.stat();
    if (stat.type == FileSystemEntityType.notFound) return null;
    return '${stat.modified.microsecondsSinceEpoch}:${stat.size}';
  }

  File _named(String name) => File(p.join(_directory.path, '$name.png'));

  @override
  Future<Uint8List?> read(String uri) async {
    final file = _fileFor(uri);
    if (file == null || !file.existsSync()) return null;
    return file.readAsBytes();
  }

  @override
  String? pathFor(String uri) => _fileFor(uri)?.path;

  @override
  Future<void> delete(String uri) async {
    final file = _fileFor(uri);
    if (file != null && file.existsSync()) await file.delete();
  }

  /// Resolves a stored URI back to a file, refusing anything outside the
  /// store's own directory.
  ///
  /// The URI comes out of the database, and a database can be restored from a
  /// backup written by another install or another device. Following an
  /// arbitrary path from it would let a corrupted or hostile row read any file
  /// the app can reach.
  File? _fileFor(String uri) {
    final parsed = Uri.tryParse(uri);
    if (parsed == null || !parsed.isScheme('file')) return null;

    final path = p.normalize(parsed.toFilePath());
    if (!p.isWithin(_directory.path, path)) return null;
    return File(path);
  }
}
