/// The everyday word for a colour.
///
/// A garment's colour is held as a measurement, with a name only when a model
/// or a person gave one, and those names are free text: "Slate", "Ink", "Off
/// white". Counting favourites needs one short list of words that every colour
/// falls into, so this finds the nearest of a few reference shades by the same
/// perceptual difference the matcher uses.
library;

import 'model/item_color.dart';

enum ColorFamily {
  black('Black', ['#1A1A1A', '#101014']),
  white('White', ['#FAFAFA', '#F4F2EC']),
  gray('Gray', ['#3F4145', '#5E6063', '#9A9A9A', '#CFCFCF', '#6E7B8B']),
  navy('Navy', ['#1F2A44', '#22305C']),
  blue('Blue', ['#1E45C8', '#3F5E87', '#5B8FD0', '#A9C7E8']),
  teal('Teal', ['#1F7A7A', '#4FB3B0']),
  green('Green', ['#2E7D32', '#7FB77E', '#556B2F', '#9CAF88', '#1F3D2B']),
  yellow('Yellow', ['#F2C82E', '#F7E89A', '#C99A1E']),
  orange('Orange', ['#E8731A', '#F2A65E']),
  red('Red', ['#C81E1E', '#8E1B24', '#5C1A2A']),
  pink('Pink', ['#F2C6D0', '#E75A9B', '#D98C9F']),
  purple('Purple', ['#6A3FA0', '#B9A2D8', '#45285E']),
  brown('Brown', ['#6B4226', '#8B5E3C', '#3E2A1E']),
  beige('Beige', ['#C3B091', '#E3D3B4']);

  const ColorFamily(this.label, this._shades);

  final String label;
  final List<String> _shades;

  /// The shade that stands for the family on a swatch.
  ItemColor get swatch => ItemColor.fromHex(_shades.first, name: label);

  static final Map<ColorFamily, List<ItemColor>> _references = {
    for (final family in values)
      family: [for (final hex in family._shades) ItemColor.fromHex(hex)],
  };

  static ColorFamily of(ItemColor color) {
    var best = ColorFamily.gray;
    var least = double.infinity;
    for (final MapEntry(key: family, value: shades) in _references.entries) {
      for (final shade in shades) {
        final difference = ItemColor.difference(color, shade);
        if (difference < least) {
          least = difference;
          best = family;
        }
      }
    }
    return best;
  }
}
