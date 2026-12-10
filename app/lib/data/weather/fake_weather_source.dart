/// A [WeatherSource] that never touches the network.
///
/// Used by tests, and by the demo build, which shows a canned London day so
/// the weather line and reasons appear in screenshots.
library;

import 'package:wardrobe_core/wardrobe_core.dart';

import 'weather_models.dart';
import 'weather_source.dart';

/// The place the demo build has "chosen".
const demoPlace = Place(
  name: 'London',
  region: 'England',
  country: 'United Kingdom',
  latitude: 51.50853,
  longitude: -0.12574,
);

class FakeWeatherSource implements WeatherSource {
  FakeWeatherSource({
    this.places = const [demoPlace],
    this.forecastFor,
    this.fail = false,
  });

  /// What every search returns.
  List<Place> places;

  /// Builds the forecast for a place; defaults to [cannedForecast].
  WeatherForecast Function(Place place)? forecastFor;

  /// Makes every call throw [WeatherUnavailable].
  bool fail;

  final List<String> searches = [];
  int forecastCalls = 0;

  @override
  Future<List<Place>> search(String query) async {
    searches.add(query);
    if (fail) throw const WeatherUnavailable('fake failure');
    return places;
  }

  @override
  Future<WeatherForecast> forecast(Place place) async {
    forecastCalls++;
    if (fail) throw const WeatherUnavailable('fake failure');
    return (forecastFor ?? cannedForecast)(place);
  }
}

const _todayWeather = Weather(
  feelsLikeLowC: 7,
  feelsLikeHighC: 12,
  rainChancePercent: 80,
  rainMm: 3.2,
  windKph: 24,
  condition: WeatherCondition.rain,
);

const _tomorrowWeather = Weather(
  feelsLikeLowC: 6,
  feelsLikeHighC: 13,
  rainChancePercent: 20,
  rainMm: 0,
  windKph: 15,
  condition: WeatherCondition.partlyCloudy,
);

/// The rest of the week: a wet day, then a dry, mild, breezy one that is the
/// day to wash, then a still one and two showery ones.
const _laterWeather = [
  Weather(
    feelsLikeLowC: 5,
    feelsLikeHighC: 11,
    rainChancePercent: 70,
    rainMm: 4,
    windKph: 20,
    condition: WeatherCondition.rain,
  ),
  Weather(
    feelsLikeLowC: 8,
    feelsLikeHighC: 16,
    rainChancePercent: 10,
    rainMm: 0,
    windKph: 18,
    condition: WeatherCondition.clear,
  ),
  Weather(
    feelsLikeLowC: 7,
    feelsLikeHighC: 15,
    rainChancePercent: 15,
    rainMm: 0,
    windKph: 5,
    condition: WeatherCondition.cloudy,
  ),
  Weather(
    feelsLikeLowC: 6,
    feelsLikeHighC: 12,
    rainChancePercent: 55,
    rainMm: 2,
    windKph: 22,
    condition: WeatherCondition.drizzle,
  ),
  Weather(
    feelsLikeLowC: 4,
    feelsLikeHighC: 10,
    rainChancePercent: 60,
    rainMm: 3,
    windKph: 30,
    condition: WeatherCondition.rain,
  ),
];

/// A cool, wet day: 9 to 14 degrees, feeling 7 to 12, rain this afternoon.
/// The week ahead has one good drying day, three days on.
WeatherForecast cannedForecast(Place place, {DateTime? at}) {
  final fetched = at ?? DateTime.now().toUtc();
  final local = fetched.toLocal();
  final today = DateTime(local.year, local.month, local.day);
  return WeatherForecast(
    place: place,
    fetchedAt: fetched,
    lowC: 9,
    highC: 14,
    currentC: 10,
    currentFeelsLikeC: 7,
    rainPeak: DayPart.afternoon,
    today: _todayWeather,
    tomorrow: _tomorrowWeather,
    days: [
      for (final (index, weather) in [
        _todayWeather,
        _tomorrowWeather,
        ..._laterWeather,
      ].indexed)
        ForecastDay(
          date: DateTime(today.year, today.month, today.day + index),
          weather: weather,
        ),
    ],
  );
}
