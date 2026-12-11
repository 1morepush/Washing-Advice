import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  test('a known currency is written with its symbol', () {
    expect(formatMoney(4.99, 'USD'), r'$4.99');
    expect(formatMoney(12, 'gbp'), '£12.00');
    expect(formatMoney(3.5, 'EUR'), '€3.50');
    expect(formatMoney(1200.4, 'JPY'), '¥1200');
  });

  test('any other keeps its code', () {
    expect(formatMoney(4.99, 'CHF'), '4.99 CHF');
    expect(formatMoney(4.99, ''), '4.99');
  });
}
