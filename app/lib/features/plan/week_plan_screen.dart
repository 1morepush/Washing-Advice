/// Outfits for the days ahead, and what has to be washed in time for them.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/back_navigation.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/motion.dart';
import '../../widgets/notice.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/state_view.dart';
import '../../widgets/status_message.dart';
import '../calendar/calendar_providers.dart';
import '../calendar/calendar_words.dart';
import '../history/wear_log.dart';
import '../outfits/outfit_controller.dart';
import '../weather/weather_providers.dart';
import 'day_picker_sheet.dart';
import 'week_plan_providers.dart';
import '../../widgets/wide_layout.dart';

/// "Today", "Tomorrow", then the day of the week.
String planDayName(CalendarDate date, CalendarDate today) => date == today
    ? 'Today'
    : date == today.next
    ? 'Tomorrow'
    : weekdayNames[date.weekday - 1];

/// What to do about [warning], as one sentence.
String warningText(PlanWarning warning, CalendarDate today) {
  final name = warning.item?.displayName ?? 'A garment here';
  final by = warning.by == today
      ? 'today'
      : warning.by == today.next
      ? 'by tomorrow'
      : 'by ${weekdayNames[warning.by.weekday - 1]}';
  return switch (warning.problem) {
    PlanProblem.needsWash => 'Wash $name $by.',
    PlanProblem.inTheWash => '$name is in the wash. Have it dry $by.',
    PlanProblem.wornBefore =>
      '$name is planned earlier in the week too. Wash it again $by.',
    PlanProblem.packedAway => '$name is packed away. Get it out $by.',
    PlanProblem.beingMended => '$name is waiting to be mended.',
    PlanProblem.gone => '$name is no longer in your wardrobe.',
  };
}

class WeekPlanScreen extends ConsumerWidget {
  const WeekPlanScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(calendarTodayProvider);
    final items = ref.watch(ownedItemsProvider);

    return Scaffold(
      appBar: ReadableAppBar(
        leading: backLeading(context, '/more'),
        title: const Text('Plan the week'),
        width: wideWidth,
      ),
      body: ContentSwitch(
        alignment: Alignment.center,
        child: items.when(
          loading: () => const Center(
            key: ValueKey('loading'),
            child: CircularProgressIndicator(),
          ),
          error: (error, _) => StatusMessage.failure(
            key: const ValueKey('error'),
            title: 'Could not read your wardrobe',
            error: error,
          ),
          data: (items) {
            if (items.isEmpty) {
              return EmptyView(
                key: const ValueKey('empty'),
                icon: Icons.event_note_outlined,
                title: 'Nothing to plan with yet',
                message: 'Add some clothes first, then lay out your week here.',
                action: FilledButton(
                  onPressed: () => context.push('/scan'),
                  child: const Text('Add a garment'),
                ),
              );
            }
            final byId = {for (final item in items) item.id: item};
            return ReadableList(
              key: const ValueKey('data'),
              width: wideWidth,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
              children: [
                // Dealt, so that the days read across in order whatever is
                // planned for each.
                CardColumns.dealt(
                  gap: 0,
                  minColumnWidth: 360,
                  children: [
                    for (var i = 0; i < planDays; i++)
                      Padding(
                        key: ValueKey(today.plusDays(i)),
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _Day(date: today.plusDays(i), byId: byId),
                      ),
                  ],
                ),
                Text(
                  'Your plan stays on this device and is in its backup.',
                  textAlign: isWide(context) ? null : TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Day extends ConsumerWidget {
  const _Day({required this.date, required this.byId});

  final CalendarDate date;
  final Map<ItemId, WardrobeItem> byId;

  Future<void> _wore(
    BuildContext context,
    WidgetRef ref,
    PlannedOutfit outfit,
  ) {
    final ids = [
      for (final id in outfit.itemIds)
        if (byId.containsKey(id)) id,
    ];
    final plan = ref.read(weekPlanProvider.notifier);
    return wearWithUndo(
      context,
      ids: ids,
      action: () async {
        final outcome = await ref.read(outfitControllerProvider).wearItems(ids);
        await plan.clear(date);
        return outcome;
      },
      alsoUndo: () => plan.put(date, outfit),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final today = ref.watch(calendarTodayProvider);
    final outfit = ref.watch(weekPlanProvider)[date];
    final weather = ref.watch(weekWeatherProvider)[date];
    final unit = ref.watch(temperatureUnitProvider);
    final warnings = [
      for (final warning in ref.watch(planWarningsProvider))
        if (warning.date == date) warning,
    ];
    final pieces = [for (final id in outfit?.itemIds ?? const []) ?byId[id]];

    return RinseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      planDayName(date, today),
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      [
                        '${date.day} ${monthNames[date.month - 1]}',
                        if (weather != null) ...[
                          'feels ${unit.range(weather.feelsLikeLowC, weather.feelsLikeHighC)}',
                          if (weather.condition != WeatherCondition.unknown)
                            weather.condition.label.toLowerCase(),
                        ],
                      ].join(' · '),
                      style: muted,
                    ),
                  ],
                ),
              ),
              if (outfit == null)
                FilledButton.tonal(
                  onPressed: () => showDayPicker(context, date),
                  child: const Text('Choose'),
                ),
            ],
          ),
          if (outfit != null) ...[
            const SizedBox(height: 12),
            if (outfit.name case final String name)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(name, style: theme.textTheme.titleSmall),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final item in pieces)
                  Tooltip(
                    message: item.displayName,
                    child: InkWell(
                      borderRadius: context.rinse.tileBorderRadius,
                      onTap: () => context.push('/item/${item.id.value}'),
                      child: Semantics(
                        label: item.displayName,
                        button: true,
                        child: ItemThumbnail(item: item, size: 64),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              [for (final item in pieces) item.displayName].join(', '),
              style: muted,
            ),
            for (final warning in warnings)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Notice(
                  icon: warning.problem == PlanProblem.needsWash
                      ? Icons.local_laundry_service_outlined
                      : Icons.info_outline,
                  text: warningText(warning, today),
                  warning: true,
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton(
                  onPressed: () =>
                      ref.read(weekPlanProvider.notifier).clear(date),
                  child: const Text('Clear'),
                ),
                TextButton(
                  onPressed: () => showDayPicker(context, date),
                  child: const Text('Change'),
                ),
                if (date == today && pieces.isNotEmpty)
                  FilledButton(
                    onPressed: () => _wore(context, ref, outfit),
                    child: const Text('I wore this'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
