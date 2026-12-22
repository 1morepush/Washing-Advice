/// Saving, wearing and deleting outfits.
///
/// A thin layer over the repository, but not a pointless one: it is where the
/// clock, the id generator and the wear recorder are brought together, so a
/// widget never has to know that saving an outfit means minting an id and
/// stamping two timestamps.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../history/wear_recorder.dart';
import '../laundry/laundry_controller.dart';

class OutfitController {
  const OutfitController(this._ref);

  final Ref _ref;

  /// Saves a suggestion under a name, returning the stored outfit.
  Future<Outfit> saveSuggestion(
    OutfitSuggestion suggestion, {
    required String name,
    required Occasion occasion,
  }) => _save(suggestion.items, name: name, occasion: occasion);

  /// The same, for an outfit a model proposed and the core let through.
  ///
  /// Once saved the two are indistinguishable, which is the point: where an
  /// outfit came from matters while it is being considered and not at all once
  /// somebody has decided they like it.
  Future<Outfit> saveStyled(
    StyledOutfit styled, {
    required String name,
    required Occasion occasion,
  }) => _save(styled.items, name: name, occasion: occasion);

  /// Saves garments that were actually worn together — a day on the calendar —
  /// as an outfit, which [saveSuggestion] cannot: it wants a suggestion the
  /// builder made.
  Future<Outfit> saveItems(
    List<WardrobeItem> items, {
    required String name,
    required Occasion occasion,
  }) => _save(items, name: name, occasion: occasion);

  Future<Outfit> _save(
    List<WardrobeItem> items, {
    required String name,
    required Occasion occasion,
  }) async {
    final now = DateTime.now();
    final outfit = Outfit(
      id: OutfitId(_ref.read(idGeneratorProvider).next()),
      name: name.trim().isEmpty ? _nameFor(items) : name.trim(),
      itemIds: items.map((item) => item.id),
      occasion: occasion,
      // Seasons are deliberately left unstated rather than guessed from the
      // garments. Empty means "any" throughout the domain, and inferring
      // "winter" from a jumper would quietly hide the outfit for nine months
      // on evidence the user never gave.
      createdAt: now,
      updatedAt: now,
    );

    await _ref.read(outfitRepositoryProvider).save(outfit);
    _ref.invalidate(savedOutfitsProvider);
    return outfit;
  }

  /// Records [ids] as worn together, and puts them in the basket.
  ///
  /// Both, and in that order, for the same reason "What did you wear today?"
  /// does both. A wear recorded without the move leaves the wardrobe offering
  /// a shirt that is on its way to the pile — and offering it again at the
  /// front door tonight, where a second tap logs the same wear twice. Every
  /// "wearing this" in the app now means the same thing.
  Future<void> wearItems(
    Iterable<ItemId> ids, {
    String? occasion,
    DateTime? at,
  }) async {
    final now = at ?? DateTime.now();
    final worn = ids.toList();
    await _ref
        .read(wearRecorderProvider)
        .recordOutfit(worn, occasion: occasion, at: now);
    await _ref
        .read(laundryControllerProvider)
        .move(worn, LifecycleState.inLaundry);
  }

  /// Records the outfit as worn: every item at the same instant, into the
  /// basket, and the outfit's own counters kept in step.
  ///
  /// The item events are the log; the outfit's [UsageStats] is a cache of how
  /// often this particular combination was chosen, which no per-item event can
  /// answer — the log knows the tee and the jeans were worn together, not that
  /// they were worn together *as this saved outfit*.
  Future<void> wear(Outfit outfit) async {
    final now = DateTime.now();
    await wearItems(outfit.itemIds, occasion: outfit.occasion.name, at: now);

    await _ref
        .read(outfitRepositoryProvider)
        .save(
          outfit.copyWith(
            usage: outfit.usage.copyWith(
              timesWorn: outfit.usage.timesWorn + 1,
              lastWornAt: now,
              firstWornAt: outfit.usage.firstWornAt ?? now,
            ),
            updatedAt: now,
          ),
        );
    _ref.invalidate(savedOutfitsProvider);
  }

  /// Puts [outfit]'s own counters back to what they were before [wear], for
  /// Undo. Only the counters: a rename made since is kept, and an outfit
  /// deleted since stays deleted.
  Future<void> unwear(Outfit outfit) async {
    final repository = _ref.read(outfitRepositoryProvider);
    for (final now in await repository.all()) {
      if (now.id != outfit.id) continue;
      await repository.save(
        now.copyWith(usage: outfit.usage, updatedAt: DateTime.now()),
      );
    }
    _ref.invalidate(savedOutfitsProvider);
  }

  Future<void> delete(OutfitId id) async {
    await _ref.read(outfitRepositoryProvider).delete(id);
    _ref.invalidate(savedOutfitsProvider);
  }

  Future<void> rename(Outfit outfit, String name) async {
    if (name.trim().isEmpty) return;
    await _ref
        .read(outfitRepositoryProvider)
        .save(outfit.copyWith(name: name.trim(), updatedAt: DateTime.now()));
    _ref.invalidate(savedOutfitsProvider);
  }

  /// A default name, so saving never demands typing.
  ///
  /// The two most identifying garments, which is what someone would say out
  /// loud — "the cream blouse and the jeans" — rather than a serial number.
  String _nameFor(List<WardrobeItem> items) =>
      items.take(2).map((i) => i.displayName).join(' + ');
}

final outfitControllerProvider = Provider<OutfitController>(
  OutfitController.new,
);
