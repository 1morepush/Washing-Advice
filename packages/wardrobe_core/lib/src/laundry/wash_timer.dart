/// A load that is running, and when it will be done.
///
/// Wet washing left in the drum creases and starts to smell within hours, and
/// it is left there because nobody was told it had finished. This holds the
/// one thing needed to say so: when it started and how long the programme runs.
library;

import '../shared/ids.dart';
import 'model/laundry_load.dart';

final class WashTimer {
  const WashTimer({
    required this.id,
    required this.startedAt,
    required this.runsFor,
    required this.itemIds,
    this.programme,
  });

  final String id;
  final DateTime startedAt;
  final Duration runsFor;

  /// The garments in the drum. The timer is over once none of them is still
  /// being washed, whatever the clock says.
  final List<ItemId> itemIds;

  final String? programme;

  DateTime get doneAt => startedAt.add(runsFor);

  bool isDone(DateTime now) => !now.isBefore(doneAt);

  Duration remaining(DateTime now) =>
      isDone(now) ? Duration.zero : doneAt.difference(now);

  WashTimer copyWith({Duration? runsFor}) => WashTimer(
        id: id,
        startedAt: startedAt,
        runsFor: runsFor ?? this.runsFor,
        itemIds: itemIds,
        programme: programme,
      );

  Map<String, Object?> toJson() => {
        'id': id,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'minutes': runsFor.inMinutes,
        'items': [for (final id in itemIds) id.value],
        if (programme != null) 'programme': programme,
      };

  /// Null for anything that does not read as a timer.
  static WashTimer? tryFromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final startedAt = DateTime.tryParse('${json['startedAt']}');
    final minutes = json['minutes'];
    final items = json['items'];
    if (id is! String || startedAt == null || minutes is! num) return null;
    if (items is! List) return null;
    return WashTimer(
      id: id,
      startedAt: startedAt,
      runsFor: Duration(minutes: minutes.toInt()),
      itemIds: [
        for (final item in items)
          if (item is String) ItemId(item),
      ],
      programme:
          json['programme'] is String ? json['programme'] as String : null,
    );
  }
}

/// How long a wash is taken to run when nothing says.
const defaultWashLength = Duration(minutes: 60);

/// How long [load] will run: the programme's usual length on this machine, or
/// an hour when no machine is set up.
Duration washLengthOf(LaundryLoad load) =>
    load.washerSetting?.estimatedDuration ?? defaultWashLength;
