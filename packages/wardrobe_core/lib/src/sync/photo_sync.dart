/// What moves when two devices share their photographs.
///
/// A garment's record travels as it is, but the picture it names does not: a
/// photo's `uri` is the storage's own name for a file, and a path on one phone
/// means nothing on the next. What *is* the same everywhere is the name the app
/// gave the picture when it stored it, which every kind of storage keeps inside
/// its URI. That name is a photograph's identity here.
///
/// This file holds the rules and nothing that touches a file or a network.
library;

import '../shared/ids.dart';
import '../wardrobe/model/lifecycle.dart';
import '../wardrobe/model/photo.dart';
import '../wardrobe/model/wardrobe_item.dart';

/// The scheme a picture's URI has while it is between devices.
///
/// Sent in place of a device's own URI, so that the path of somebody's home
/// folder does not leave it. It is the one the browser's storage already uses,
/// deliberately: that is what a phone with an older version of the app holds,
/// and seeing its own photographs come back under another name it would show
/// each of them twice.
const String sharedPhotoScheme = 'wa-image';

/// A picture's name as a URI that belongs to no device in particular.
String sharedPhotoUri(String name) => '$sharedPhotoScheme:$name';

final RegExp _name = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]{0,199}$');

/// The name inside [uri], whichever device's storage wrote it, or null when it
/// is not a stored picture.
///
/// Null for anything that could climb out of a directory once joined to one:
/// the URI may have come from another device, and it is about to be a path.
String? photoNameIn(String uri) {
  final parsed = Uri.tryParse(uri);
  if (parsed == null) return null;

  final String name;
  switch (parsed.scheme) {
    case 'file':
      if (parsed.pathSegments.isEmpty) return null;
      final last = parsed.pathSegments.last;
      // Every stored file ends this way, whatever format is inside it.
      if (!last.endsWith('.png')) return null;
      name = last.substring(0, last.length - '.png'.length);
    case sharedPhotoScheme || 'wa-memory':
      name = parsed.path;
    default:
      return null;
  }
  return _name.hasMatch(name) && !name.contains('..') ? name : null;
}

/// Whether [nameOrUri] is a cutout a person finished by hand.
///
/// It is the name that says so, and the app is what writes it there; see
/// `cutoutNameFor`. Known here because a merge must not trade one for a cutout
/// that took no effort to make.
bool isHandFinishedCutout(String nameOrUri) =>
    nameOrUri.contains('-cutout-edited');

/// A picture some garment shows, and what it is.
final class SharedPhoto {
  const SharedPhoto({
    required this.name,
    required this.isCutout,
    this.owners = const {},
  });

  final String name;

  /// Made from a photograph rather than being one, and so replaceable.
  final bool isCutout;

  /// The garments that show it. What tells a picture nobody wants any more
  /// from one whose garment this device has simply never heard of.
  final Set<ItemId> owners;

  /// Every picture [items] show between them, each once, in order.
  ///
  /// Deleted garments show nothing. A photograph of somebody in three garments
  /// is one picture, and a picture that is anywhere an original is an original.
  static List<SharedPhoto> shownBy(Iterable<WardrobeItem> items) {
    final cutouts = <String, bool>{};
    final owners = <String, Set<ItemId>>{};
    void add(ItemId owner, String? uri, {required bool isCutout}) {
      final name = uri == null ? null : photoNameIn(uri);
      if (name == null) return;
      cutouts.update(name, (was) => was && isCutout, ifAbsent: () => isCutout);
      (owners[name] ??= {}).add(owner);
    }

    for (final item in items) {
      if (item.lifecycle == LifecycleState.removed) continue;
      for (final photo in item.photos.photos) {
        add(item.id, photo.uri, isCutout: false);
        add(item.id, photo.cutoutUri, isCutout: true);
      }
    }
    return [
      for (final MapEntry(:key, :value) in cutouts.entries)
        SharedPhoto(name: key, isCutout: value, owners: owners[key]!),
    ];
  }
}

/// What to do about one picture.
enum PhotoMove {
  /// Both sides have the same bytes.
  nothing,

  /// Send this device's.
  upload,

  /// Fetch the remote's.
  download,

  /// Neither side has it. Whichever device took it has not sent it yet.
  wait,

  /// Both have one, they differ, and each keeps its own.
  keepBoth,
}

/// Decides what to do about [photo], comparing digests of its bytes.
///
/// [local] is what this device holds, [remote] what the remote does, and
/// [agreed] what both held when they last matched: with that, the side that
/// still has it is the side that has not changed.
///
/// An original photograph already here is never replaced by anything. Nothing
/// in the app rewrites one — a retake is a new photograph with its own name —
/// so two that differ means something went wrong, and the answer to that is not
/// to destroy one of them.
///
/// A cutout is rewritten in place whenever it is made again. If both devices
/// did that, one finished by hand here is sent and anything else gives way to
/// the remote's. Whichever loses can be made again from the original.
PhotoMove photoMove(
  SharedPhoto photo, {
  required String? local,
  required String? remote,
  required String? agreed,
}) {
  if (local == null) {
    return remote == null ? PhotoMove.wait : PhotoMove.download;
  }
  if (remote == null) return PhotoMove.upload;
  if (local == remote) return PhotoMove.nothing;

  if (agreed == remote) return PhotoMove.upload;
  if (!photo.isCutout) return PhotoMove.keepBoth;
  if (agreed == local) return PhotoMove.download;
  return isHandFinishedCutout(photo.name)
      ? PhotoMove.upload
      : PhotoMove.download;
}

extension RenamePhotos on WardrobeItem {
  /// This garment with every picture's URI passed through [rename].
  ///
  /// Photos that turn out to be the same picture under two devices' names for
  /// it become one. A wardrobe synced before photographs were could hold both,
  /// and would otherwise show the photo twice.
  WardrobeItem withPhotoUris(String Function(String uri) rename) {
    if (photos.isEmpty) return this;

    final byUri = <String, ItemPhoto>{};
    for (final photo in photos.photos) {
      final uri = rename(photo.uri);
      final cutout = photo.cutoutUri == null ? null : rename(photo.cutoutUri!);
      final held = byUri[uri];
      byUri[uri] = ItemPhoto(
        uri: uri,
        cutoutUri: held?.cutoutUri ?? cutout,
        role: photo.role,
        capturedAt: photo.capturedAt,
        width: photo.width,
        height: photo.height,
        isPrimary: photo.isPrimary || (held?.isPrimary ?? false),
      );
    }
    final renamed = PhotoSet(byUri.values.toList());
    return renamed == photos ? this : copyWith(photos: renamed);
  }
}
