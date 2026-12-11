/// When to wash: the Basket's card that reads the week's weather for drying.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/theme.dart';
import 'package:washing_advice/data/weather/fake_weather_source.dart';
import 'package:washing_advice/data/weather/weather_models.dart';
import 'package:washing_advice/features/laundry/drying_days_card.dart';
import 'package:washing_advice/features/weather/weather_providers.dart';

void main() {
  const place = Place(name: 'London', latitude: 51.5, longitude: -0.1);
  // A Wednesday.
  final now = DateTime(2026, 12, 9, 8);

  Future<void> pump(
    WidgetTester tester,
    WeatherView view, {
    Size size = const Size(400, 900),
    double textScale = 1,
    WeatherUnit unit = WeatherUnit.celsius,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          weatherViewProvider.overrideWithValue(view),
          weatherClockProvider.overrideWithValue(() => now),
          temperatureUnitProvider.overrideWith((ref) => unit),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          home: const Scaffold(
            body: SingleChildScrollView(child: DryingDaysCard()),
          ),
        ),
      ),
    );
  }

  WeatherReady ready() {
    final forecast = cannedForecast(place, at: now.toUtc());
    return WeatherReady(forecast, DressingNeeds.of(forecast.today));
  }

  testWidgets('names the best day to dry outside, and why', (tester) async {
    await pump(tester, ready());

    expect(find.text('When to wash'), findsOneWidget);
    // Today and Friday are wet, Thursday is only fair; Saturday is dry, mild
    // and breezy.
    expect(
      find.text(
        'Saturday is the best day to dry outside: dry, mild, a breeze, '
        'up to 16°.',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Saturday: Good drying, up to 16°'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Today: Dry indoors, up to 12°'),
      findsOneWidget,
    );
  });

  testWidgets('says the temperature in the person\'s unit', (tester) async {
    await pump(tester, ready(), unit: WeatherUnit.fahrenheit);

    expect(find.textContaining('up to 61°'), findsWidgets);
  });

  testWidgets('says so when no day is good for drying outside', (tester) async {
    final forecast = cannedForecast(place, at: now.toUtc());
    final wet = WeatherForecast(
      place: place,
      fetchedAt: forecast.fetchedAt,
      today: forecast.today,
      lowC: forecast.lowC,
      highC: forecast.highC,
      days: [
        for (final day in forecast.days)
          ForecastDay(date: day.date, weather: forecast.today),
      ],
    );
    await pump(tester, WeatherReady(wet, DressingNeeds.of(wet.today)));

    expect(
      find.text(
        'No good drying days this week. Use a rack indoors or the dryer.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('shows nothing without a week of weather', (tester) async {
    await pump(tester, const WeatherOff());
    expect(find.text('When to wash'), findsNothing);

    await pump(tester, const WeatherNoPlace());
    expect(find.text('When to wash'), findsNothing);

    final forecast = cannedForecast(place, at: now.toUtc());
    final noWeek = WeatherForecast(
      place: place,
      fetchedAt: forecast.fetchedAt,
      today: forecast.today,
      lowC: forecast.lowC,
      highC: forecast.highC,
    );
    await pump(tester, WeatherReady(noWeek, DressingNeeds.of(noWeek.today)));
    expect(find.text('When to wash'), findsNothing);
  });

  testWidgets('fits 320 wide at a large text size', (tester) async {
    await pump(tester, ready(), size: const Size(320, 900), textScale: 1.6);
    expect(tester.takeException(), isNull);
  });

  test('day names count from today', () {
    final today = DateTime(2026, 12, 9);
    expect(dayName(DateTime(2026, 12, 9), today), 'Today');
    expect(dayName(DateTime(2026, 12, 10), today), 'Tomorrow');
    expect(dayName(DateTime(2026, 12, 12), today), 'Saturday');
  });
}
