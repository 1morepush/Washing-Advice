import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

Weather day({
  double high = 18,
  double low = 9,
  double? rain = 5,
  double? mm = 0,
  double? wind = 15,
  WeatherCondition sky = WeatherCondition.partlyCloudy,
}) =>
    Weather(
      feelsLikeLowC: low,
      feelsLikeHighC: high,
      rainChancePercent: rain,
      rainMm: mm,
      windKph: wind,
      condition: sky,
    );

void main() {
  group('dryingOutlook', () {
    test('a dry, mild, breezy day is good', () {
      final verdict = dryingOutlook(day());
      expect(verdict.outlook, DryingOutlook.good);
      expect(verdict.reasons, ['dry', 'mild', 'a breeze']);
    });

    test('rain by the sky, the chance or the total is poor', () {
      expect(
        dryingOutlook(day(sky: WeatherCondition.rain)).outlook,
        DryingOutlook.poor,
      );
      expect(dryingOutlook(day(rain: 40)).outlook, DryingOutlook.poor);
      expect(dryingOutlook(day(rain: 39)).outlook, isNot(DryingOutlook.poor));
      expect(dryingOutlook(day(mm: 1)).outlook, DryingOutlook.poor);
      expect(dryingOutlook(day(rain: 60)).reasons, ['rain likely']);
    });

    test('too cold or gale windy is poor', () {
      expect(dryingOutlook(day(high: 4)).outlook, DryingOutlook.poor);
      expect(dryingOutlook(day(high: 4)).reasons, ['too cold']);
      expect(dryingOutlook(day(high: 5)).outlook, DryingOutlook.fair);
      expect(dryingOutlook(day(wind: 46)).outlook, DryingOutlook.poor);
      expect(dryingOutlook(day(wind: 45)).outlook, DryingOutlook.good);
    });

    test('dry but cool, still or only mostly dry is fair', () {
      expect(dryingOutlook(day(high: 13)).outlook, DryingOutlook.fair);
      expect(dryingOutlook(day(wind: 7)).outlook, DryingOutlook.fair);
      expect(dryingOutlook(day(wind: 7)).reasons, contains('little wind'));
      expect(dryingOutlook(day(rain: 25)).outlook, DryingOutlook.fair);
      expect(dryingOutlook(day(rain: 25)).reasons.first, 'mostly dry');
    });

    test('missing numbers are not held against a day', () {
      final verdict = dryingOutlook(
        day(rain: null, mm: null, wind: null, sky: WeatherCondition.clear),
      );
      expect(verdict.outlook, DryingOutlook.fair);
      expect(verdict.reasons, ['dry', 'mild']);
    });
  });

  group('bestDryingDay', () {
    test('picks the best outlook, the earlier of equals', () {
      expect(
        bestDryingDay([day(rain: 80), day(wind: 3), day(), day()]),
        2,
      );
    });

    test('a fair day beats waiting when nothing is good', () {
      expect(bestDryingDay([day(rain: 80), day(high: 10)]), 1);
    });

    test('is null when every day is for drying indoors', () {
      expect(bestDryingDay([day(rain: 90), day(high: 0)]), isNull);
      expect(bestDryingDay(const []), isNull);
    });
  });
}
