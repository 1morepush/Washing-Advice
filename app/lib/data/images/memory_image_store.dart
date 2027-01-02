/// An in-memory image store, for tests and the demo build.
///
/// It used to hand back `data:` URIs, which read pleasantly — the URI *is* the
/// image, so nothing has to look anything up. The shared contract suite showed
/// why that was wrong: `read` decoded the URI rather than consulting the map,
/// so **deleting an image had no observable effect**. Every other
/// implementation forgets a deleted image; this one kept answering with it, and
/// the map it maintained was never actually read.
///
/// A test double that behaves differently from the thing it stands in for is
/// worse than no double at all, so this now returns a reference like the
/// others. As a side effect the URIs stopped being base64 blobs the length of
/// the image, which were being written into wardrobe rows in every test.
library;

import 'dart:typed_data';

import 'image_store.dart';

/// The scheme this store issues and answers to.
const String memoryImageScheme = 'wa-memory';

class MemoryImageStore implements ImageStore, NamedImageStore {
  final Map<String, Uint8List> _bytes = {};
  final Map<String, int> _saves = {};

  /// How many images are held, for tests that assert nothing leaked.
  int get length => _bytes.length;

  @override
  Future<String> save(Uint8List bytes, {required String name}) async {
    // Keyed by name so a regenerated cutout replaces its predecessor rather
    // than accumulating, matching the other two stores.
    _bytes[name] = bytes;
    _saves[name] = (_saves[name] ?? 0) + 1;
    return uriFor(name);
  }

  @override
  String uriFor(String name) => '$memoryImageScheme:$name';

  @override
  Future<String?> stampOf(String uri) async {
    final name = _nameFrom(uri);
    return _bytes.containsKey(name) ? '${_saves[name]}' : null;
  }

  @override
  Future<Uint8List?> read(String uri) async {
    final name = _nameFrom(uri);
    return name == null ? null : _bytes[name];
  }

  @override
  Future<void> delete(String uri) async {
    final name = _nameFrom(uri);
    if (name != null) _bytes.remove(name);
  }

  String? _nameFrom(String uri) {
    final parsed = Uri.tryParse(uri);
    if (parsed == null || !parsed.isScheme(memoryImageScheme)) return null;
    final name = parsed.path;
    return name.isEmpty ? null : name;
  }
}

/// Keeps pictures for this session, when the real store would not open.
///
/// Not a [NamedImageStore], and that is the point. Sync points every garment at
/// wherever this device keeps its pictures, and saves that; done while the real
/// store was missing for one launch, it would leave the whole wardrobe pointing
/// at memory that is gone by the next. With no names to go by, sync moves the
/// garments and leaves their pictures as they are.
class TemporaryImageStore implements ImageStore {
  final _held = MemoryImageStore();

  @override
  Future<String> save(Uint8List bytes, {required String name}) =>
      _held.save(bytes, name: name);

  @override
  Future<Uint8List?> read(String uri) => _held.read(uri);

  @override
  Future<void> delete(String uri) => _held.delete(uri);
}
