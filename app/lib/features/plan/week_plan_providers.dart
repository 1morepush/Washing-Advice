/// The week ahead: the plan, its forecast, and what is in its way.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../calendar/calendar_providers.dart';
import '../weather/weather_providers.dart';

/// How many days can be planned, today included: as far as a forecast is worth
/// dressing by.
const planDays = 7;

/// Kept on this phone. A plan is not synced: it is ids on dates, and two phones
/// merging two of them would make a third that nobody chose.
final weekPlanProvider = StateNotifierProvider<WeekPlanController, WeekPlan>(
  (ref) => WeekPlanController(
    ref.watch(settingsStoreProvider),
    ref.watch(calendarTodayProvider),
  ),
);

class WeekPlanController extends StateNotifier<WeekPlan> {
  WeekPlanController(this._settings, CalendarDate today)
    : super(_settings.weekPlan.from(today));

  final SettingsStore _settings;

  Future<void> put(CalendarDate date, PlannedOutfit outfit) =>
      _keep(state.withDay(date, outfit));

  Future<void> clear(CalendarDate date) => _keep(state.without(date));

  Future<void> _keep(WeekPlan plan) async {
    state = plan;
    await _settings.setWeekPlan(plan);
  }
}

/// The weather on each day there is a forecast for.
final weekWeatherProvider = Provider<Map<CalendarDate, Weather>>((ref) {
  final view = ref.watch(weatherViewProvider);
  if (view is! WeatherReady) return const {};
  return {
    for (final day in view.forecast.days)
      CalendarDate(day.date.year, day.date.month, day.date.day): day.weather,
  };
});

final planWarningsProvider = Provider<List<PlanWarning>>((ref) {
  final items = ref.watch(ownedItemsProvider).valueOrNull;
  // Nothing is known to be missing until the wardrobe has been read.
  if (items == null) return const [];
  return planWarnings(
    ref.watch(weekPlanProvider),
    items: items,
    today: ref.watch(calendarTodayProvider),
  );
});

/// Up to three outfits for [day], dressed for its forecast.
///
/// Leaves out what is planned for another day and will need a wash after it.
/// Jeans and shoes may repeat, as they do in life.
final dayIdeasProvider =
    Provider.family<List<OutfitSuggestion>, (CalendarDate, Occasion)>((
      ref,
      asked,
    ) {
      final (date, occasion) = asked;
      final items = ref.watch(ownedItemsProvider).valueOrNull ?? const [];
      final elsewhere = {
        for (final MapEntry(:key, :value)
            in ref.watch(weekPlanProvider).days.entries)
          if (key != date) ...value.itemIds,
      };
      final weather = ref.watch(weekWeatherProvider)[date];
      return ref
          .watch(outfitBuilderProvider)
          .suggest(
            items,
            OutfitRequest(
              occasion: occasion,
              count: 3,
              needs: weather == null ? null : DressingNeeds.of(weather),
              exclude: {
                for (final item in items)
                  if (elsewhere.contains(item.id) && washedAfterEachWear(item))
                    item.id,
              },
            ),
          );
    });
