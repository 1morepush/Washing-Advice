/// "Dry by": when what is on the Drying pile should be dry.
///
/// Sits at the top of the Drying pile. Each garment is counted from when it
/// moved there, which is when it was hung up or put in. One line per place it
/// could be drying: on the line (only with today's forecast, and not on a day
/// for drying indoors), on a rack indoors, and in the dryer (only for what the
/// labels allow). Each line names the garment that takes longest, because
/// that is the one to feel before bringing the lot in.
///
/// The hours are the core's ([estimateDrying]): rough, from the fibre and
/// weight of each garment, and meant to answer "before dinner or tomorrow?",
/// not to the minute. A web app cannot ring at the time, so it says it.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../widgets/rinse_kit.dart';
import '../../core/providers.dart';
import '../weather/weather_providers.dart';
import 'drying_days_card.dart';
import 'laundry_controller.dart';

/// The clock the card reads. Overridden in tests.
final dryByClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Today's outlook for drying outside, or null without a forecast.
final todaysDryingOutlookProvider = Provider<DryingOutlook?>((ref) {
  final view = ref.watch(weatherViewProvider);
  if (view is! WeatherReady) return null;
  final now = ref.watch(dryByClockProvider)();
  for (final day in view.forecast.days) {
    if (day.date.year == now.year &&
        day.date.month == now.month &&
        day.date.day == now.day) {
      return dryingOutlook(day.weather).outlook;
    }
  }
  return null;
});

/// When each garment on the Drying pile was put there, from the history.
///
/// Not `updatedAt`, which moves with every edit: renaming a wet jumper, or
/// giving it a new cutout, would hang it up again.
final dryingSinceProvider = FutureProvider<Map<ItemId, DateTime>>((ref) async {
  final pile = ref.watch(pileProvider(LifecycleState.beingDried));
  final log = ref.watch(eventLogProvider);
  final since = <ItemId, DateTime>{};
  for (final item in pile.valueOrNull ?? const <WardrobeItem>[]) {
    for (final event in withoutRetracted(await log.forItem(item.id))) {
      // An undo that puts it back on the line did not hang it up again.
      if (event case LifecycleChanged(
        to: LifecycleState.beingDried,
        isUndo: false,
      )) {
        since[item.id] = event.occurredAt;
      }
    }
  }
  return since;
});

/// When outside drying stops being worth it: the evening damp comes in.
const _lineComesInHour = 18;

class DryByCard extends ConsumerWidget {
  const DryByCard({super.key, required this.items});

  final List<WardrobeItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (items.isEmpty) return const SizedBox.shrink();
    final now = ref.watch(dryByClockProvider)();
    final outlook = ref.watch(todaysDryingOutlookProvider);
    final theme = Theme.of(context);

    final since = ref.watch(dryingSinceProvider).valueOrNull ?? const {};
    // A garment with no such move on record was put there by a version that
    // kept none; its last change is the nearest there is.
    DateTime started(WardrobeItem item) =>
        (since[item.id] ?? item.updatedAt).toLocal();

    final lines = <Widget>[];
    for (final place in DryingPlace.values) {
      if (place == DryingPlace.outside &&
          (outlook == null || outlook == DryingOutlook.poor)) {
        continue;
      }
      final estimate = estimateDrying(
        items,
        place,
        startedAt: started,
        outlook: outlook,
      );
      final doneAt = estimate.doneAt;
      if (doneAt == null) continue;
      lines.add(
        _Line(
          place: place,
          text: dryWhen(context, doneAt, now),
          detail: [
            if (items.length > 1 && estimate.slowest != null)
              '${estimate.slowest!.name} takes longest',
            if (place == DryingPlace.outside &&
                doneAt.hour >= _lineComesInHour &&
                doneAt.isAfter(now))
              'bring it in by six and finish indoors',
            if (estimate.unsuitable.isNotEmpty)
              '${_names(estimate.unsuitable)} should not go in',
          ].join('; '),
        ),
      );
    }
    if (lines.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: RinseCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.schedule, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Dry by',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            ...lines,
            const SizedBox(height: 4),
            Text(
              'Rough times from each fabric, counted from when it moved to '
              'Drying. Thick seams and hoods take longest; feel them first.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.place, required this.text, required this.detail});

  final DryingPlace place;
  final String text;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(switch (place) {
            DryingPlace.outside => Icons.wb_sunny_outlined,
            DryingPlace.indoors => Icons.house_outlined,
            DryingPlace.dryer => Icons.local_laundry_service_outlined,
          }, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${place.label}: $text',
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (detail.isNotEmpty)
                  Text(
                    _capitalised(detail),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// `dry now`, `about 4:30 PM`, `tomorrow about 9:00 AM`.
String dryWhen(BuildContext context, DateTime doneAt, DateTime now) {
  if (!doneAt.isAfter(now)) return 'should be dry now';
  final time = MaterialLocalizations.of(
    context,
  ).formatTimeOfDay(TimeOfDay.fromDateTime(doneAt));
  final day = dayName(doneAt, now);
  return switch (day) {
    'Today' => 'about $time',
    'Tomorrow' => 'tomorrow about $time',
    _ => '$day about $time',
  };
}

String _names(List<WardrobeItem> items) => items.length <= 2
    ? items.map((item) => item.name).join(' and ')
    : '${items.length} things';

String _capitalised(String text) =>
    text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);
