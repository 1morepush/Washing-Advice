/// The append-only history of everything that happens to a wardrobe.
///
/// The event log is the source of truth. `WardrobeItem.usage` holds counters,
/// but they are a *cache* — a projection of these events, rebuildable at any
/// time. That distinction is what makes the history trustworthy: an incorrectly
/// incremented counter can be repaired by replaying, and questions nobody
/// anticipated ("how many times did I wear this before it started fading?")
/// remain answerable because the raw facts were never thrown away.
///
/// Events are sealed, so adding a new kind forces every projection to handle it
/// rather than silently ignoring it.
library;

import '../laundry/model/laundry_record.dart';
import '../shared/ids.dart';
import '../wardrobe/model/condition.dart';
import '../wardrobe/model/lifecycle.dart';
import '../wardrobe/model/ownership.dart';

/// The [WardrobeEvent.typeName] of an [ItemWorn], for asking a log for wears
/// alone.
const String wornEventType = 'worn';

/// The [WardrobeEvent.typeName] of a [LifecycleChanged].
const lifecycleChangedEventType = 'lifecycleChanged';

/// Something that happened to one item.
sealed class WardrobeEvent {
  const WardrobeEvent({
    required this.id,
    required this.itemId,
    required this.occurredAt,
    DateTime? recordedAt,
  }) : _recordedAt = recordedAt;

  final EventId id;
  final ItemId itemId;

  /// When the event actually happened, which may be earlier than when it was
  /// recorded — people log yesterday's wash this morning.
  final DateTime occurredAt;

  final DateTime? _recordedAt;

  /// When this was written down, on the device that wrote it.
  ///
  /// Distinct from [occurredAt] because the two answer different questions and
  /// conflating them loses data. History is ordered by when things *happened*;
  /// sync selects what to send by when things were *recorded*. Using
  /// [occurredAt] for the second means a wear logged today for yesterday is
  /// older than the sync cursor and is never sent — silently, permanently, and
  /// only on the devices that did not record it.
  ///
  /// Defaults to [occurredAt] when absent, which is the right backfill for
  /// events stored before this field existed: their recording time is unknown
  /// and cannot have been earlier than the thing they describe.
  DateTime get recordedAt => _recordedAt ?? occurredAt;

  /// Short machine-readable type name, used in storage and JSON.
  String get typeName;

  Map<String, Object?> toJson() => {
        'type': typeName,
        'id': id.value,
        'itemId': itemId.value,
        'occurredAt': occurredAt.toIso8601String(),
        'recordedAt': recordedAt.toIso8601String(),
        ...payload,
      };

  /// Fields specific to this event type.
  Map<String, Object?> get payload => const {};

  /// Rebuilds an event from storage.
  static WardrobeEvent fromJson(Map<String, Object?> json) {
    final id = EventId(json['id']! as String);
    final itemId = ItemId(json['itemId']! as String);
    final occurredAt = DateTime.parse(json['occurredAt']! as String);
    // Absent on anything written before the field existed. `recordedAt` falls
    // back to `occurredAt`, so those events sync once more and then settle.
    final recordedAt = switch (json['recordedAt']) {
      final String text => DateTime.parse(text),
      _ => null,
    };

    return switch (json['type']! as String) {
      'purchased' => ItemPurchased(
          id: id,
          itemId: itemId,
          occurredAt: occurredAt,
          recordedAt: recordedAt,
          purchase: PurchaseInfo.fromJson(
            json['purchase']! as Map<String, Object?>,
          ),
        ),
      'added' => ItemAdded(
          id: id,
          itemId: itemId,
          occurredAt: occurredAt,
          recordedAt: recordedAt,
        ),
      'worn' => ItemWorn(
          id: id,
          itemId: itemId,
          occurredAt: occurredAt,
          recordedAt: recordedAt,
          occasion: json['occasion'] as String?,
        ),
      'washed' => ItemWashed(
          id: id,
          itemId: itemId,
          occurredAt: occurredAt,
          recordedAt: recordedAt,
          record: LaundryRecord.fromJson(
            json['record']! as Map<String, Object?>,
          ),
        ),
      'repaired' => ItemRepaired(
          id: id,
          itemId: itemId,
          occurredAt: occurredAt,
          recordedAt: recordedAt,
          description: json['description'] as String?,
        ),
      'conditionObserved' => ConditionObserved(
          id: id,
          itemId: itemId,
          occurredAt: occurredAt,
          recordedAt: recordedAt,
          observation: WearObservation.fromJson(
            json['observation']! as Map<String, Object?>,
          ),
        ),
      'lifecycleChanged' => LifecycleChanged(
          id: id,
          itemId: itemId,
          occurredAt: occurredAt,
          recordedAt: recordedAt,
          to: LifecycleState.parse(json['to']! as String),
          note: json['note'] as String?,
          retracts: {
            for (final id in json['retracts'] as List<Object?>? ?? const [])
              if (id is String) EventId(id),
          },
        ),
      final unknown => throw FormatException('Unknown event type "$unknown"'),
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WardrobeEvent &&
          other.runtimeType == runtimeType &&
          other.id == id;

  @override
  int get hashCode => Object.hash(runtimeType, id);

  @override
  String toString() => '$typeName(${itemId.value} @ $occurredAt)';
}

/// The item was bought.
final class ItemPurchased extends WardrobeEvent {
  const ItemPurchased({
    required super.id,
    required super.itemId,
    required super.occurredAt,
    super.recordedAt,
    required this.purchase,
  });

  final PurchaseInfo purchase;

  @override
  String get typeName => 'purchased';

  @override
  Map<String, Object?> get payload => {'purchase': purchase.toJson()};
}

/// The item entered the wardrobe.
final class ItemAdded extends WardrobeEvent {
  const ItemAdded({
    required super.id,
    required super.itemId,
    required super.occurredAt,
    super.recordedAt,
  });

  @override
  String get typeName => 'added';
}

/// The item was worn.
final class ItemWorn extends WardrobeEvent {
  const ItemWorn({
    required super.id,
    required super.itemId,
    required super.occurredAt,
    super.recordedAt,
    this.occasion,
  });

  /// What it was worn for, when known — feeds outfit suggestions later.
  final String? occasion;

  @override
  String get typeName => wornEventType;

  @override
  Map<String, Object?> get payload => {
        if (occasion != null) 'occasion': occasion,
      };
}

/// The item was washed, with the settings used.
final class ItemWashed extends WardrobeEvent {
  const ItemWashed({
    required super.id,
    required super.itemId,
    required super.occurredAt,
    super.recordedAt,
    required this.record,
  });

  final LaundryRecord record;

  @override
  String get typeName => 'washed';

  @override
  Map<String, Object?> get payload => {'record': record.toJson()};
}

/// The item was mended or altered.
final class ItemRepaired extends WardrobeEvent {
  const ItemRepaired({
    required super.id,
    required super.itemId,
    required super.occurredAt,
    super.recordedAt,
    this.description,
  });

  final String? description;

  @override
  String get typeName => 'repaired';

  @override
  Map<String, Object?> get payload => {
        if (description != null) 'description': description,
      };
}

/// Wear or damage was noticed.
final class ConditionObserved extends WardrobeEvent {
  const ConditionObserved({
    required super.id,
    required super.itemId,
    required super.occurredAt,
    super.recordedAt,
    required this.observation,
  });

  final WearObservation observation;

  @override
  String get typeName => 'conditionObserved';

  @override
  Map<String, Object?> get payload => {'observation': observation.toJson()};
}

/// The item moved to a new lifecycle state — stored, donated, discarded.
final class LifecycleChanged extends WardrobeEvent {
  const LifecycleChanged({
    required super.id,
    required super.itemId,
    required super.occurredAt,
    super.recordedAt,
    required this.to,
    this.note,
    this.retracts = const {},
  });

  final LifecycleState to;
  final String? note;

  /// The events this one takes back: what "Undo" records.
  ///
  /// The log is append-only, so a mis-tapped "Wearing this" cannot be erased;
  /// it is answered by an event that puts the garment back where it was and
  /// names what no longer counts. See [withoutRetracted].
  ///
  /// Carried on a move rather than being an event type of its own because
  /// every earlier version of the app can read a move. One of those, opened
  /// on the same data, sees the garment go back and still counts the wear,
  /// where a type it had never heard of would stop it reading the history.
  final Set<EventId> retracts;

  /// Whether this move is an undo rather than something that happened.
  bool get isUndo => retracts.isNotEmpty;

  @override
  String get typeName => lifecycleChangedEventType;

  @override
  Map<String, Object?> get payload => {
        'to': to.name,
        if (note != null) 'note': note,
        if (retracts.isNotEmpty)
          'retracts': [for (final id in retracts) id.value],
      };
}

/// [events] with everything an undo took back left out.
///
/// The undo itself stays: it is where the garment went. Whatever counts or
/// displays history reads through this; sync and backups do not, because the
/// other side needs the whole record to come to the same answer.
List<WardrobeEvent> withoutRetracted(Iterable<WardrobeEvent> events) {
  final all = events.toList();
  final gone = {
    for (final event in all)
      if (event is LifecycleChanged) ...event.retracts,
  };
  if (gone.isEmpty) return all;
  return [
    for (final event in all)
      if (!gone.contains(event.id)) event,
  ];
}
