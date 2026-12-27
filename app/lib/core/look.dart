/// What somebody has chosen about how the app looks and is laid out.
///
/// Light or dark is not here: that is `Appearance`, which the web page also
/// reads before the app has started. This is everything else, and every default
/// is what the app did before there was a choice.
library;

import 'package:flutter/material.dart' show Color;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The colour of buttons, links and what is selected.
///
/// Only that. The stage colours (basket, washing, drying) mean something and
/// stay put, and so do warnings.
enum Accent {
  blue('Blue', Color(0xFF1E73C8), Color(0xFF6CB6F5)),
  green('Green', Color(0xFF1B7A4B), Color(0xFF6CCB98)),
  purple('Purple', Color(0xFF7048C6), Color(0xFFB79DF5)),
  pink('Pink', Color(0xFFB8336A), Color(0xFFF292B6)),
  orange('Orange', Color(0xFFB04A0C), Color(0xFFF2A068)),
  graphite('Graphite', Color(0xFF46566A), Color(0xFFB4C2D1));

  const Accent(this.label, this.onLight, this.onDark);

  final String label;

  /// The fill in Light, dark enough to carry white words.
  final Color onLight;

  /// The fill in Dark and AMOLED, light enough to be read on black.
  final Color onDark;
}

/// How round cards, tiles and boxes are.
enum Corners {
  round('Round', 1),
  soft('Soft', 0.5),
  square('Square', 0.15);

  const Corners(this.label, this.scale);

  final String label;
  final double scale;
}

/// How big the pictures in the wardrobe are.
enum PictureSize {
  small('Small', 120),
  medium('Medium', 180),
  large('Large', 400);

  const PictureSize(this.label, this.widest);

  final String label;

  /// The widest a tile gets before another column is added.
  final double widest;
}

/// The size of words, on top of the phone's own setting.
///
/// A web app on an iPhone is never told the phone's text size, so for some
/// people this is the only way to larger words.
enum TextSize {
  standard('Standard', 1),
  large('Large', 1.15),
  larger('Larger', 1.3);

  const TextSize(this.label, this.scale);

  final String label;
  final double scale;
}

/// The places that can be taken off the bottom bar. The wardrobe is home and
/// More is where the others go, so those two stay.
const optionalPlaces = {
  '/today': 'Today',
  '/laundry': 'Laundry',
  '/outfits': 'Outfits',
  '/sell': 'Sell',
};

/// How many places the bar has room for: a sixth would break "Wardrobe" inside
/// the word on a small phone.
const placesOnBar = 5;

/// Off the bar until somebody says otherwise. One has to be, and selling is not
/// a thing done every day.
const _offBar = {'/sell'};

final class Look {
  const Look({
    this.accent = Accent.blue,
    this.corners = Corners.round,
    this.pictures = PictureSize.medium,
    this.text = TextSize.standard,
    this.listView = false,
    this.opensOn = '/',
    this.offBar = _offBar,
  });

  /// Reads what was stored, one choice at a time: a value this build does not
  /// know, from a newer version or a damaged file, falls back to the default
  /// without taking the others with it.
  factory Look.fromJson(Map<String, Object?> json) {
    T pick<T extends Enum>(String key, List<T> values, T fallback) =>
        values.asNameMap()[json[key]] ?? fallback;

    final opensOn = json['opensOn'];
    final chosen = {
      if (json['offBar'] case final List<Object?> routes)
        for (final route in routes)
          if (route is String && optionalPlaces.containsKey(route)) route,
    };
    // Stored before there was a Today, when all the places fitted. One of them
    // has to go under More now, and it is never the one the app opens on.
    final offBar = chosen.isNotEmpty
        ? chosen
        : opensOn == '/sell'
        ? {'/today'}
        : _offBar;
    return Look(
      accent: pick('accent', Accent.values, Accent.blue),
      corners: pick('corners', Corners.values, Corners.round),
      pictures: pick('pictures', PictureSize.values, PictureSize.medium),
      text: pick('text', TextSize.values, TextSize.standard),
      listView: json['listView'] == true,
      opensOn:
          opensOn is String &&
              optionalPlaces.containsKey(opensOn) &&
              !offBar.contains(opensOn)
          ? opensOn
          : '/',
      offBar: offBar,
    );
  }

  final Accent accent;
  final Corners corners;
  final PictureSize pictures;
  final TextSize text;

  /// Whether the wardrobe opens as a list instead of pictures.
  final bool listView;

  /// The address of the place the app opens on.
  final String opensOn;

  /// The addresses of places moved from the bottom bar to More.
  final Set<String> offBar;

  Map<String, Object?> toJson() => {
    'accent': accent.name,
    'corners': corners.name,
    'pictures': pictures.name,
    'text': text.name,
    'listView': listView,
    'opensOn': opensOn,
    'offBar': offBar.toList(),
  };

  Look copyWith({
    Accent? accent,
    Corners? corners,
    PictureSize? pictures,
    TextSize? text,
    bool? listView,
    String? opensOn,
    Set<String>? offBar,
  }) => Look(
    accent: accent ?? this.accent,
    corners: corners ?? this.corners,
    pictures: pictures ?? this.pictures,
    text: text ?? this.text,
    listView: listView ?? this.listView,
    opensOn: opensOn ?? this.opensOn,
    offBar: offBar ?? this.offBar,
  );

  /// Whether another place fits on the bar.
  bool get hasRoomOnBar =>
      optionalPlaces.length + 2 - offBar.length < placesOnBar;

  /// With the place at [route] on the bar or off it.
  ///
  /// Nothing changes when the bar is full: something has to come off first.
  ///
  /// Taking away the place the app opens on puts the opening back to the
  /// wardrobe, rather than opening somewhere the bar does not show.
  Look withPlace(String route, {required bool onBar}) => onBar && !hasRoomOnBar
      ? this
      : copyWith(
          offBar: onBar ? ({...offBar}..remove(route)) : {...offBar, route},
          opensOn: !onBar && opensOn == route ? '/' : opensOn,
        );

  @override
  bool operator ==(Object other) =>
      other is Look &&
      other.accent == accent &&
      other.corners == corners &&
      other.pictures == pictures &&
      other.text == text &&
      other.listView == listView &&
      other.opensOn == opensOn &&
      other.offBar.length == offBar.length &&
      other.offBar.containsAll(offBar);

  @override
  int get hashCode => Object.hash(
    accent,
    corners,
    pictures,
    text,
    listView,
    opensOn,
    Object.hashAllUnordered(offBar),
  );
}

/// The look in force. A plain default that `main()` seeds from the store, so
/// that a screen which only wants to know how big to draw a tile does not need
/// preferences wired up first.
final lookProvider = StateProvider<Look>((ref) => const Look());
