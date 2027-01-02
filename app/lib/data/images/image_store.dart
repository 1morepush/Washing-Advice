/// Where photographs and cutouts live on disk.
///
/// Images do **not** go in the database. A wardrobe of two hundred garments
/// with a front shot and a cutout each is hundreds of megabytes; putting that
/// in SQLite makes every query slower, every backup enormous, and every read
/// of an item drag its pixels along whether or not anything is going to draw
/// them.
///
/// So the database stores a URI and the bytes sit beside it as files. That is
/// exactly what `ItemPhoto.uri` being "deliberately opaque" was for.
library;

import 'dart:typed_data';

import 'package:wardrobe_core/wardrobe_core.dart';

/// Reads and writes image bytes.
///
/// An interface because the web has no filesystem: the demo and any browser
/// build keep bytes in memory and hand back `data:` URIs, while a phone writes
/// real files. Nothing above this line knows which.
abstract interface class ImageStore {
  /// Stores [bytes] and returns the URI to record on the item.
  Future<String> save(Uint8List bytes, {required String name});

  /// Reads bytes back, or null if the file is gone.
  ///
  /// Null rather than throwing: an image can vanish when a user clears app
  /// storage or restores a backup that carried the database but not the
  /// files, and a wardrobe that crashes rather than showing a placeholder in
  /// that situation is worse than useless.
  Future<Uint8List?> read(String uri);

  Future<void> delete(String uri);
}

/// An [ImageStore] whose images are ordinary files.
///
/// A separate, optional interface rather than a method on [ImageStore]: the
/// browser and the demo have no files, and the port should not have to invent
/// an answer for them. Callers that can use a path (to let Flutter decode
/// straight from disk) ask `store is FileBackedImageStore`; everything else
/// keeps reading bytes.
abstract interface class FileBackedImageStore {
  /// The file behind [uri], or null if it is not one this store owns.
  /// Says nothing about whether the file still exists.
  String? pathFor(String uri);
}

/// An [ImageStore] that can say where a picture *would* be.
///
/// What sync needs, and optional for the same reason [FileBackedImageStore] is.
/// A garment arriving from another device names its pictures as that device
/// stored them; each has to be pointed at this device's place for a picture of
/// that name before the picture itself is here.
abstract interface class NamedImageStore {
  /// The URI [ImageStore.save] would return for [name].
  String uriFor(String name);

  /// Something cheap that is different once the image at [uri] is, or null when
  /// there is no image. Saves hashing every photograph to find the one that
  /// changed.
  Future<String?> stampOf(String uri);
}

/// Names a stored image deterministically.
///
/// Derived from the item and role rather than random, so re-running a cutout
/// overwrites the old one instead of leaking a file per attempt.
///
/// [takenAt] separates photographs that share a role. A retaken front shot must
/// not be written over the one it replaces: the item keeps each photo's own
/// `width` and `height`, so overwriting the bytes and leaving the record
/// would leave the old dimensions describing the new picture. It also keeps the
/// original, which the user may want back if the second attempt is worse.
///
/// Omitted, the name is what it always was — images stored before retaking
/// existed keep their URIs, and nothing has to be migrated.
String imageName(
  ItemId id,
  PhotoRole role, {
  DateTime? takenAt,
  bool cutout = false,
}) =>
    '${id.value}-${role.name}'
    '${takenAt == null ? '' : '-${takenAt.toUtc().microsecondsSinceEpoch}'}'
    '${cutout ? '-cutout' : ''}';

/// The name for [photo]'s cutout.
///
/// Always timestamped, including for photographs whose own name is not — the
/// only requirement is that one photo's cutout does not collide with another's.
/// Regenerating a cutout for a photo stored before this existed therefore
/// writes a new file, so callers delete the superseded one rather than leaving
/// it behind.
///
/// A cutout the person finished by hand in the mask editor is named with
/// [handEditedSuffix] on the end (`edited: true`). That is the marker "Redo
/// cutouts" reads: it lives in the name rather than in a new field on the photo
/// so nothing in the core, the sync merge or a backup has to learn about it,
/// and an old build that does not know the marker simply sees a cutout.
String cutoutNameFor(ItemId id, ItemPhoto photo, {bool edited = false}) =>
    '${imageName(id, photo.role, takenAt: photo.capturedAt, cutout: true)}'
    '${edited ? handEditedSuffix : ''}';

/// What the mask editor appends to a cutout's name when it saves one.
const handEditedSuffix = '-edited';

/// Whether [cutoutUri] is a cutout a person edited by hand.
///
/// Cutouts saved before the marker existed read as automatic. That is the
/// honest limit: there was no way to tell them apart, and the alternative —
/// treating every existing cutout as hand-made — would make "Redo cutouts" a
/// button that does nothing on exactly the wardrobes that need it.
bool isHandEditedCutout(String? cutoutUri) =>
    cutoutUri != null && isHandFinishedCutout(cutoutUri);

/// Names a stored photograph on a listing.
///
/// In the shape of [imageName] and for the same reasons: derived from the owner
/// and what the picture is of, so that nothing is named by chance, with the
/// time it was taken to tell apart the photographs that share a shot. A
/// listing can carry several of a flaw, or of any other angle, and the second
/// must not be written over the first.
///
/// [takenAt] is required, unlike for [imageName], where leaving it out is what
/// keeps photographs stored before retaking existed at the URIs they have. A
/// listing has no such history: every one of its photographs is new, and a name
/// without a time would be a name two of them could share.
///
/// A listing made from a garment does not use this for the garment's own
/// photographs. It points at the files the wardrobe already has, which is also
/// why deleting a listing must never delete them.
String listingImageName(
  ListingId id,
  ListingShot shot, {
  required DateTime takenAt,
}) => '${id.value}-${shot.name}-${takenAt.toUtc().microsecondsSinceEpoch}';

/// Names the original of a photo that several garments were found in.
///
/// Not derived from an item, unlike [imageName], because it belongs to none of
/// them: a photo of somebody in a jumper, jeans and a hat is one file that
/// three garments each point at. Deleting any one of those garments must leave
/// the file for the other two, which is why nothing about the name says whose
/// it is.
///
/// [batch] is when the photos were added and [number] is which of them this
/// is, counted from one, so two photos from one batch cannot share a name.
String wornPhotoName(DateTime batch, int number) =>
    'worn-${batch.toUtc().microsecondsSinceEpoch}-$number';
