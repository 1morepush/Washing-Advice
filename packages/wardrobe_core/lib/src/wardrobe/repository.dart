/// Storage for the wardrobe.
///
/// The core defines what storage must do; it has no opinion on how. The app
/// implements this over Drift and SQLite, a test implements it over a list, and
/// a future sync layer wraps it — none of which the domain needs to know.
///
/// Also included is an in-memory implementation. It is not only a test double:
/// it holds the *semantics* of every filter in one readable place, so the Drift
/// implementation has something to be checked against. A query that behaves
/// differently in SQL than it does here is a bug in the SQL, and the shared
/// test suite in `test/wardrobe/repository_test.dart` runs against both.
library;

import '../care/care_resolver.dart';
import '../care/rules/care_rule.dart';
import '../events/event_log.dart';
import '../events/projections.dart';
import '../events/wardrobe_event.dart';
import '../shared/ids.dart';
import 'model/lifecycle.dart';
import 'model/wardrobe_item.dart';
import 'query.dart';

/// Lookups for code that acts on a garment somebody is looking at.
extension LiveItems on WardrobeRepository {
  /// The item, or null if it does not exist *or has been deleted*.
  ///
  /// [WardrobeRepository.byId] returns a deleted item's tombstone, because
  /// sync has to merge against it. Every screen that edits a garment — a care
  /// label, a stain, a retake — wants this instead: reached by a deep link to
  /// a garment deleted on another phone, those screens used to carry on and
  /// write onto a row nobody can see.
  Future<WardrobeItem?> liveById(ItemId id) async {
    final item = await byId(id);
    return item?.lifecycle == LifecycleState.removed ? null : item;
  }
}

/// Reads and writes wardrobe items.
abstract interface class WardrobeRepository {
  /// One item, or null when nothing has that id.
  Future<WardrobeItem?> byId(ItemId id);

  /// The items with these ids, in the order asked, in one lookup.
  ///
  /// Ids that match nothing are skipped rather than reported, and an id given
  /// twice comes back once. Like [byId] this includes a deleted item's
  /// tombstone. For a screen that shows many garments at once — a page of
  /// saved outfits is a few dozen — where asking [byId] for each is one round
  /// trip to the database per garment.
  Future<List<WardrobeItem>> byIds(Iterable<ItemId> ids);

  /// Every item matching [query], ordered and paged as it asks.
  Future<List<WardrobeItem>> query(WardrobeQuery query);

  /// How many items match, ignoring [WardrobeQuery.limit] and
  /// [WardrobeQuery.offset] — for "42 items" above a paged list.
  Future<int> count(WardrobeQuery query);

  /// Inserts or replaces.
  Future<void> save(WardrobeItem item);

  /// Inserts or replaces several at once.
  ///
  /// Separate from [save] because a pile scan produces a dozen items in one
  /// go, and a storage layer can make that one transaction.
  Future<void> saveAll(Iterable<WardrobeItem> items);

  /// Removes an item entirely.
  ///
  /// Rarely the right operation — an item the user no longer owns should move
  /// to a terminal [LifecycleState] instead, which keeps it out of the wardrobe
  /// while preserving its history for cost-per-wear and statistics. This exists
  /// for genuine mistakes, like an item scanned twice.
  Future<void> delete(ItemId id);

  /// Results for [query], re-emitted whenever they change.
  ///
  /// The wardrobe screen watches rather than polls, so saving an item after a
  /// scan makes it appear without anyone having to remember to refresh.
  Stream<List<WardrobeItem>> watch(WardrobeQuery query);

  /// Every brand present in the wardrobe, for building a filter list.
  Future<List<String>> knownBrands();

  /// Every country any garment says it was made in, sorted.
  ///
  /// For the filter sheet, which offers what the wardrobe actually contains
  /// rather than a list of every country in the world.
  Future<List<String>> knownCountries();
}

/// Keeps cached usage counters in step with the event log.
///
/// `WardrobeItem.usage` is a projection of events, so appending an event and
/// leaving the item alone would make the cache stale. This pairs the two.
///
/// Deliberately a separate interface rather than methods on the repository:
/// wardrobe storage and event history are different concerns with different
/// implementations, and only the code recording an event needs both.
final class WardrobeRecorder {
  const WardrobeRecorder({required this.items, required this.events});

  final WardrobeRepository items;
  final EventLog events;

  /// Appends [event] and refreshes the affected item's cached counters.
  ///
  /// Returns the updated item, or null if the event refers to one that is not
  /// in the wardrobe — which is not an error, since events outlive items.
  Future<WardrobeItem?> record(WardrobeEvent event) async {
    await events.append(event);

    final item = await items.byId(event.itemId);
    if (item == null) return null;

    var refreshed = item.copyWith(
      usage: UsageProjection.forItem(
        event.itemId,
        await events.forItem(event.itemId),
      ),
      // When it was written down, not when it happened: a wear logged today
      // for last week is a change made today, and stamping it with last week
      // would put the garment behind the sync cursor.
      updatedAt: event.recordedAt.isAfter(item.updatedAt)
          ? event.recordedAt
          : item.updatedAt,
    );
    // The number of washes is one of the things care is worked out from.
    if (refreshed.usage.timesWashed != item.usage.timesWashed) {
      refreshed = refreshed.withCurrentCare();
    }
    await items.save(refreshed);
    return refreshed;
  }

  /// Records what the user says about washing [item], and re-resolves its care.
  ///
  /// Re-resolving here rather than leaving it to the caller is the same rule
  /// the scan flow follows: a stored item whose `care` disagreed with the
  /// facts it was derived from is the failure mode that damages clothes, and
  /// the way to prevent it is to make the write and the derivation one step.
  ///
  /// An empty [care] clears the statement rather than recording an empty one,
  /// so somebody who changes their mind gets the rule table back.
  Future<WardrobeItem> setOwnCare({
    required WardrobeItem item,
    required CareConstraint care,
    CareResolver resolver = const CareResolver(),
    DateTime? now,
  }) async {
    final stated = care.statesNothing ? null : care;
    final updated = item.copyWith(
      ownCare: stated,
      clearOwnCare: stated == null,
      updatedAt: now ?? DateTime.now(),
    );

    final resolved = updated.copyWith(care: resolver.forItem(updated).profile);
    await items.save(resolved);
    return resolved;
  }
}
