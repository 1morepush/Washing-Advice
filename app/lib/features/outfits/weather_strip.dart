/// Today's weather, at the top of Ideas.
///
/// One compact line with a refresh beside it, then what the day asks of every
/// outfit below. What the wardrobe lacks for it ([WeatherGaps]) comes after the
/// outfits, and the switch to ignore the weather is with the other filters.
/// With no city chosen it is a one-line invitation instead, and with weather
/// switched off or unavailable it is nothing or a quiet note: the ideas below
/// work exactly as they did before weather existed.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../data/weather/weather_models.dart';
import '../weather/weather_providers.dart';
import '../../widgets/wide_layout.dart';

/// "London · 9–14°, feels 7° · rain likely this afternoon".
///
/// Pure, so the wording is tested without a widget. "Feels" is the current
/// feels-like when the source gave one and the day's feels-like range when it
/// did not.
String weatherLine(WeatherForecast forecast, WeatherUnit unit) {
  final today = forecast.today;
  final feels = forecast.currentFeelsLikeC != null
      ? 'feels ${unit.degrees(forecast.currentFeelsLikeC!)}'
      : 'feels ${unit.range(today.feelsLikeLowC, today.feelsLikeHighC)}';

  final needs = DressingNeeds.of(today);
  final sky = needs.snow
      ? 'snow'
      : needs.rainLikely
      ? ['rain likely', ?forecast.rainPeak?.phrase].join(' ')
      : needs.rainPossible
      ? 'chance of rain'
      : today.condition == WeatherCondition.unknown
      ? null
      : today.condition.label.toLowerCase();

  return [
    forecast.place.name,
    '${unit.range(forecast.lowC, forecast.highC)}, $feels',
    ?sky,
    if (needs.windy) 'windy',
  ].join(' · ');
}

class WeatherStrip extends ConsumerWidget {
  const WeatherStrip({this.reasons = const [], super.key});

  /// What the weather asks of every suggestion, said here once.
  final List<String> reasons;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final unit = ref.watch(temperatureUnitProvider);

    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return switch (ref.watch(weatherViewProvider)) {
      WeatherOff() => const SizedBox.shrink(),
      WeatherNoPlace() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text('Set a city to dress for the weather.', style: muted),
            TextButton(
              onPressed: () => context.push('/settings'),
              child: const Text('Set a city'),
            ),
          ],
        ),
      ),
      WeatherLoading() => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text('Checking the weather…', style: muted),
      ),
      WeatherMissing(:final place) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text('Weather unavailable for ${place.name}.', style: muted),
            TextButton(
              onPressed: () => refreshWeather(ref),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
      WeatherReady(:final forecast) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
                // Beside the words in a wide window, where the far edge is not
                // near anything.
                fit: isWide(context) ? FlexFit.loose : FlexFit.tight,
                child: Semantics(
                  container: true,
                  child: Text(
                    weatherLine(forecast, unit),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Refresh weather',
                onPressed: () => refreshWeather(ref),
                icon: const Icon(Icons.refresh, size: 20),
              ),
            ],
          ),
          for (final reason in reasons) Text(reason, style: muted),
        ],
      ),
    };
  }
}

/// What the wardrobe has nothing for today, under the outfits.
class WeatherGaps extends ConsumerWidget {
  const WeatherGaps({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(weatherViewProvider);
    final items = ref.watch(ownedItemsProvider).valueOrNull;
    if (view is! WeatherReady ||
        items == null ||
        ref.watch(ignoreWeatherProvider)) {
      return const SizedBox.shrink();
    }
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final gap in weatherGaps(items, view.needs))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              gap,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}
