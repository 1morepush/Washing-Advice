/// Deleting garments for good, one from its page or several from the Wardrobe.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import 'shared_photos.dart';

/// Deletes [items], which nothing can take back.
///
/// From a [ProviderContainer] rather than a widget's `ref`, because the page or
/// the selection that asked is often gone before the last file is.
Future<void> deleteGarments(
  ProviderContainer container,
  Iterable<WardrobeItem> items,
) async {
  final repository = container.read(wardrobeRepositoryProvider);
  final images = container.read(imageStoreProvider);

  for (final item in items) {
    // Every file this item ever produced: the originals and any cutout made
    // from them. Left behind, they are bytes nothing will ever read again —
    // and on a platform that already has a storage-quota problem, an orphaned
    // photo per deleted item is exactly the kind of thing that adds up.
    //
    // Except a file another garment still shows: the photo of a person is
    // stored once for every garment found in it. Sell listings hold their own
    // copies.
    final shared = await urisHeldByOthers(repository, item);
    for (final photo in item.photos.photos) {
      if (!shared.contains(photo.uri)) await images.delete(photo.uri);
      if (photo.cutoutUri case final String cutoutUri
          when !shared.contains(cutoutUri)) {
        await images.delete(cutoutUri);
      }
    }

    // A garment that no longer exists cannot stay in a saved outfit — the same
    // cleanup retiring an item already relies on, including dropping an outfit
    // left with fewer than two members.
    await container.read(outfitRepositoryProvider).removeItem(item.id);

    // Set directly rather than through `transitionTo`: deletion is not a
    // lifecycle transition anything should be able to refuse, and a duplicate
    // that had already been marked donated must still be deletable. The photo
    // paths go with the files — a row nothing will show has no use for them.
    final now = DateTime.now();
    await repository.save(
      item.copyWith(
        lifecycle: LifecycleState.removed,
        photos: PhotoSet.empty,
        updatedAt: now,
      ),
    );
    await container
        .read(eventLogProvider)
        .append(
          LifecycleChanged(
            id: EventId(container.read(idGeneratorProvider).next()),
            itemId: item.id,
            occurredAt: now,
            recordedAt: now,
            to: LifecycleState.removed,
          ),
        );
    container.invalidate(itemProvider(item.id));
  }

  container
    ..invalidate(ownedItemsProvider)
    ..invalidate(ownedCountProvider)
    ..invalidate(wearsProvider)
    ..invalidate(savedOutfitsProvider)
    ..invalidate(knownBrandsProvider);
}
