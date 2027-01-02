/// Making the app your own, in Settings: colour, shape, size and layout.
///
/// Every choice is applied as it is tapped, to the page it is tapped on, so
/// there is no preview and nothing to save.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/look.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../widgets/motion.dart';
import '../../widgets/wide_layout.dart';

/// Stores [look], then shows it.
Future<void> _use(WidgetRef ref, Look look) async {
  final store = ref.read(settingsStoreProvider);
  final shown = ref.read(lookProvider.notifier);
  await store.setLook(look);
  shown.state = look;
}

/// Colour, corners and text size. Part of Appearance.
class LookSection extends ConsumerWidget {
  const LookSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(lookProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Heading('Color'),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (final accent in Accent.values)
              _Swatch(
                accent: accent,
                selected: accent == look.accent,
                onTap: () => _use(ref, look.copyWith(accent: accent)),
              ),
          ],
        ),
        _Pick(
          title: 'Corners',
          options: {for (final c in Corners.values) c: c.label},
          chosen: look.corners,
          onChosen: (corners) => _use(ref, look.copyWith(corners: corners)),
        ),
        _Pick(
          title: 'Text size',
          options: {for (final t in TextSize.values) t: t.label},
          chosen: look.text,
          onChosen: (text) => _use(ref, look.copyWith(text: text)),
        ),
      ],
    );
  }
}

/// What is where: the wardrobe, the first screen and the bottom bar.
class LayoutSection extends ConsumerWidget {
  const LayoutSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final look = ref.watch(lookProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Pick(
          title: 'Wardrobe shows',
          options: const {false: 'Pictures', true: 'A list'},
          chosen: look.listView,
          onChosen: (list) => _use(ref, look.copyWith(listView: list)),
        ),
        _Pick(
          title: 'Picture size',
          options: {for (final p in PictureSize.values) p: p.label},
          chosen: look.pictures,
          onChosen: (size) => _use(ref, look.copyWith(pictures: size)),
        ),
        _Pick(
          title: 'Open the app on',
          options: {
            '/': 'Wardrobe',
            for (final MapEntry(key: route, value: name)
                in optionalPlaces.entries)
              if (!look.offBar.contains(route)) route: name,
          },
          chosen: look.opensOn,
          onChosen: (route) => _use(ref, look.copyWith(opensOn: route)),
        ),
        _Heading(isWide(context) ? 'On the side bar' : 'On the bottom bar'),
        for (final MapEntry(key: route, value: name) in optionalPlaces.entries)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(name),
            subtitle: !look.offBar.contains(route)
                ? null
                : Text(
                    look.hasRoomOnBar
                        ? 'Under More'
                        : 'Under More. The bar is full: take one off first.',
                  ),
            value: !look.offBar.contains(route),
            onChanged: look.offBar.contains(route) && !look.hasRoomOnBar
                ? null
                : (on) => _use(ref, look.withPlace(route, onBar: on)),
          ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: look == const Look()
              ? null
              : () => _use(ref, const Look()),
          child: const Text('Put it all back'),
        ),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

/// One question with a few short answers.
class _Pick<T> extends StatelessWidget {
  const _Pick({
    required this.title,
    required this.options,
    required this.chosen,
    required this.onChosen,
  });

  final String title;
  final Map<T, String> options;
  final T chosen;
  final ValueChanged<T> onChosen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _Heading(title),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final MapEntry(key: value, value: label) in options.entries)
            ChoiceChip(
              label: Text(label),
              selected: value == chosen,
              onSelected: (_) => onChosen(value),
            ),
        ],
      ),
    ],
  );
}

/// A colour to tap: 48dp to the finger, and named to a screen reader.
class _Swatch extends StatelessWidget {
  const _Swatch({
    required this.accent,
    required this.selected,
    required this.onTap,
  });

  final Accent accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final light = scheme.brightness == Brightness.light;
    final color = light ? accent.onLight : accent.onDark;
    return Tooltip(
      message: accent.label,
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        inMutuallyExclusiveGroup: true,
        selected: selected,
        label: accent.label,
        child: InkResponse(
          onTap: onTap,
          radius: 26,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: AnimatedContainer(
                duration: motion(context, quick),
                width: selected ? 44 : 34,
                height: selected ? 44 : 34,
                decoration: BoxDecoration(
                  color: color,
                  shape: BoxShape.circle,
                  border: selected
                      ? Border.all(color: context.rinse.well, width: 3)
                      : null,
                ),
                // A tick as well as a size, so the answer does not rest on
                // telling two circles apart.
                child: selected
                    ? Icon(
                        Icons.check,
                        size: 22,
                        color: light ? Colors.white : Colors.black,
                      )
                    : null,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
