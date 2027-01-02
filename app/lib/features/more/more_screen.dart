/// The places that are not on the bar: Ask, buying, planning, packing, repairs,
/// the calendar and year, Insights and Settings.
///
/// A list in words rather than four more icons, for the reason the drawer it
/// replaces gave: a feature with an unlabelled icon is a feature nobody finds.
/// Each opens over the bar, as its own screen with a Back arrow, and Back
/// returns here.
///
/// Ask is first. It had a seat on the bar until Sell took it, and of what is
/// left it is the one a person is most likely to come looking for.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/look.dart';
import '../../core/theme.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/wide_layout.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: ReadableAppBar(title: const Text('More'), width: wideWidth),
    body: ReadableList(
      width: wideWidth,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        _Places(
          children: [
            // First, since they were a tap away until somebody moved them.
            for (final place in AppDestination.values)
              if (ref.watch(lookProvider).offBar.contains(place.route))
                _Place(
                  icon: place.icon,
                  title: place.label,
                  subtitle: switch (place) {
                    AppDestination.sell => 'Listings, prices and what sold',
                    _ =>
                      isWide(context)
                          ? 'Moved here from the side bar'
                          : 'Moved here from the bottom bar',
                  },
                  route: place.route,
                  onBar: true,
                ),
            const _Place(
              icon: Icons.chat_bubble_outline,
              title: 'Ask',
              subtitle: 'Questions about your clothes and their care',
              route: '/ask',
            ),
            const _Place(
              icon: Icons.shopping_bag_outlined,
              title: 'Should I buy this?',
              subtitle: 'Check it against what you own',
              route: '/buy',
            ),
            const _Place(
              icon: Icons.event_note_outlined,
              title: 'Plan the week',
              subtitle: 'Outfits for the days ahead',
              route: '/plan',
            ),
            const _Place(
              icon: Icons.luggage_outlined,
              title: 'Packing',
              subtitle: 'What to take, from what you own',
              route: '/packing',
            ),
            const _Place(
              icon: Icons.calendar_month_outlined,
              title: 'Calendar',
              subtitle: 'What you wore, day by day',
              route: '/calendar',
            ),
            const _Place(
              icon: Icons.swap_vert,
              title: 'Seasonal swap',
              subtitle: 'Pack away what the season does not need',
              route: '/swap',
            ),
            const _Place(
              icon: Icons.handyman_outlined,
              title: 'Repairs',
              subtitle: 'What needs mending, and how',
              route: '/repairs',
            ),
            const _Place(
              icon: Icons.auto_awesome_outlined,
              title: 'Year in review',
              subtitle: 'Most worn, best value and forgotten',
              route: '/year',
            ),
            const _Place(
              icon: Icons.insights_outlined,
              title: 'Insights',
              subtitle: 'What your wardrobe is made of and how it is used',
              route: '/insights',
            ),
            const _Place(
              icon: Icons.settings_outlined,
              title: 'Settings',
              subtitle: 'Machines, reminders, sync and appearance',
              route: '/settings',
            ),
          ],
        ),
      ],
    ),
  );
}

/// One card of rows on a phone, and a card each, side by side, in a window where
/// those rows would put the arrow an arm's length from the words.
class _Places extends StatelessWidget {
  const _Places({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    if (!isWide(context)) return GroupCard(children: children);
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns =
            (constraints.maxWidth / MediaQuery.textScalerOf(context).scale(320))
                .floor()
                .clamp(1, 3);
        // A grid of one height, and not columns each at their own pace: the
        // cards all say the same kind of thing. Tall enough for a second line
        // of words, which most need at the narrower widths.
        final height = 40 + MediaQuery.textScalerOf(context).scale(56);
        return Column(
          spacing: 16,
          children: [
            for (var row = 0; row < children.length; row += columns)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 16,
                children: [
                  for (var i = row; i < row + columns; i++)
                    Expanded(
                      child: i < children.length
                          ? RinseCard(
                              padding: EdgeInsets.zero,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minHeight: height),
                                child: Center(
                                  heightFactor: 1,
                                  child: children[i],
                                ),
                              ),
                            )
                          : const SizedBox.shrink(),
                    ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _Place extends StatelessWidget {
  const _Place({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.route,
    this.onBar = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String route;

  /// One of the bar's own places: gone to, with the bar still there, rather
  /// than opened over it.
  final bool onBar;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      leading: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          borderRadius: context.rinse.tileBorderRadius,
        ),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, color: scheme.onPrimaryContainer),
        ),
      ),
      title: Text(
        title,
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      trailing: Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
      onTap: () => onBar ? context.go(route) : context.push(route),
    );
  }
}
