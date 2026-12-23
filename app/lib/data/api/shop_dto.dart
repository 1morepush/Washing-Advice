/// What the server read off a shop's page.
library;

import 'package:wardrobe_core/wardrobe_core.dart';

import 'scan_dto.dart';

final class ShopReading {
  const ShopReading({
    required this.garment,
    this.name,
    this.price,
    this.currency,
  });

  final GarmentScanResult garment;
  final String? name;

  /// Null unless the page showed it, and never without [currency].
  final double? price;
  final String? currency;
}

/// Null when the server had no garment to report, whatever its reason. The app
/// does the same thing for all of them: it goes on from the link alone.
ShopReading? shopReadingFromJson(Map<String, Object?> json) {
  if (json['status'] != 'ok') return null;
  final garment = json['garment'];
  if (garment is! Map<String, Object?>) {
    throw ScanContractError('the shop reading had no "garment"');
  }
  final price = json['price'];
  final currency = json['currency'];
  final priced = price is num && price > 0 && currency is String;
  return ShopReading(
    garment: garmentResultFromJson(garment),
    name: json['name'] is String ? json['name']! as String : null,
    price: priced ? price.toDouble() : null,
    currency: priced ? currency : null,
  );
}
