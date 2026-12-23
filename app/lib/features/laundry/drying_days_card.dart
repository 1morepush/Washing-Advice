/// When to wash, from the week's weather: the best day to dry outside, and a
/// row of the week's days, each marked good, fair or indoors.
///
/// Sits at the top of the Basket, which is where the question comes up: a pile
/// that is waiting can wait for Thursday if Thursday is dry and breezy. Shown
/// only when the forecast is on and has a week in it; without a city the
/// Outfits screen already asks for one, and a second prompt here would nag.
///
/// The judgement is the core's ([dryingOutlook], [bestDryingDay]); this says
/// it in words and draws the week.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../data/weather/weather_models.dart';
import '../../widgets/rinse_kit.dart';
import '../weather/weather_providers.dart';

const _weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _weekdayNames = [
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
  'Sunday',
];

/// `Today`, `Tomorrow` or the weekday's name, for [date] counted from [today].
String dayName(DateTime date, DateTime today) {
  final day = DateTime(date.year, date.month, date.day);
  final base = DateTime(today.year, today.month, today.day);
  final ahead = day.difference(base).inHours ~/ 24;
  if (ahead == 0) return 'Today';
  if (ahead == 1) return 'Tomorrow';
  return _weekdayNames[date.weekday - 1];
}

/// The headline: which day, and why.
String dryingHeadline(
  List<ForecastDay> days,
  DateTime today,
  WeatherUnit unit,
) {
  final best = bestDryingDay([for (final day in days) day.weather]);
  if (best == null) {
    return 'No good drying days this week. Use a rack indoors or the dryer.';
  }
  final day = days[best];
  final verdict = dryingOutlook(day.weather);
  final name = dayName(day.date, today);
  final why = [
    ...verdict.reasons,
    'up to ${unit.degrees(day.weather.feelsLikeHighC)}',
  ].join(', ');
  final lead = verdict.outlook == DryingOutlook.good
      ? '$name is the best day to dry outside'
      : '$name is the best of a damp week for drying outside';
  return '$lead: $why.';
}

class DryingDaysCard extends ConsumerWidget {
  const DryingDaysCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(weatherViewProvider);
    if (view is! WeatherReady || view.forecast.days.isEmpty) {
      return const SizedBox.shrink();
    }
    final days = view.forecast.days;
    final unit = ref.watch(temperatureUnitProvider);
    final today = ref.watch(weatherClockProvider)();
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: RinseCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'When to wash',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              dryingHeadline(days, today, unit),
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            // One row whatever the width, so the week reads as a week.
            Row(
              children: [
                for (final (index, day) in days.indexed) ...[
                  if (index > 0) const SizedBox(width: 4),
                  Expanded(
                    child: _Day(day: day, unit: unit, today: today),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Text(
              "For ${view.forecast.place.name}. Some labels say no sun.",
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

/// One day of the week: its name, a mark for the outlook, its high.
class _Day extends StatelessWidget {
  const _Day({required this.day, required this.unit, required this.today});

  final ForecastDay day;
  final WeatherUnit unit;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final outlook = dryingOutlook(day.weather).outlook;
    final (icon, background, foreground) = switch (outlook) {
      DryingOutlook.good => (
        Icons.wb_sunny_outlined,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      DryingOutlook.fair => (
        Icons.cloud_outlined,
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      DryingOutlook.poor => (
        Icons.umbrella_outlined,
        scheme.surfaceContainerHighest,
        scheme.onSurfaceVariant,
      ),
    };
    final name = dayName(day.date, today);
    final short = name == 'Today' ? 'Today' : _weekdays[day.date.weekday - 1];

    return Semantics(
      container: true,
      label:
          '$name: ${outlook.label}, up to '
          '${unit.degrees(day.weather.feelsLikeHighC)}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 6),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(12),
        ),
        // Shrinks to its seventh of the card on a narrow phone or at a large
        // text size, rather than wrapping "Today" or spilling out.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                short,
                style: TextStyle(
                  color: foreground,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Icon(icon, size: 20, color: foreground),
              Text(
                unit.degrees(day.weather.feelsLikeHighC),
                style: TextStyle(color: foreground),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
