/// Navigation between the app's top-level places.
///
/// A bottom bar of five, because the places someone moves between all day —
/// the wardrobe, today, the washing, what to wear — belong under a thumb, and a
/// menu behind an icon hid every one of them. There are six places and room for
/// five, so one is always under More: Sell, until somebody chooses otherwise.
/// Ask, Packing, Insights and Settings are used far less often and live there
/// too.
///
/// Each place keeps its own history: the shell is a `StatefulShellRoute`, so
/// switching away and back finds the screen, its stack and its scroll where
/// they were left, and tapping the place you are already in returns it to its
/// first screen.
///
/// Only screens that are *part of* a place sit inside the shell and show the
/// bar (the laundry's Worn Today, say). Anything that is a task of its own — a
/// garment, a listing being written, a scan, a stain, a pile photo, Ask,
/// Settings — is pushed over the whole shell and covers the bar, so the bar
/// never offers a way out of the middle of one.
library;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/look.dart';
import '../features/laundry/wash_timer_card.dart' show WashWatch;
import '../features/wardrobe/wardrobe_screen.dart'
    show wardrobeSearchRequestProvider, wardrobeSelectionProvider;
import 'motion.dart';
import 'rinse_kit.dart';

/// One place on the bar, in the order they appear.
enum AppDestination {
  wardrobe('Wardrobe', '/', Icons.checkroom_outlined, Icons.checkroom),
  today('Today', '/today', Icons.today_outlined, Icons.today),
  laundry(
    'Laundry',
    '/laundry',
    Icons.local_laundry_service_outlined,
    Icons.local_laundry_service,
  ),
  outfits('Outfits', '/outfits', Icons.style_outlined, Icons.style),
  sell('Sell', '/sell', Icons.sell_outlined, Icons.sell),
  more('More', '/more', Icons.more_horiz, Icons.more_horiz);

  const AppDestination(this.label, this.route, this.icon, this.selectedIcon);

  final String label;
  final String route;
  final IconData icon;
  final IconData selectedIcon;
}

/// How far the bottom bar's labels follow the system text size.
const _maxBarTextScale = 1.05;
const desktopShellBreakpoint = 900.0;

bool isDesktopShellWidth(double width) => width >= desktopShellBreakpoint;

class AppShell extends ConsumerWidget {
  const AppShell({required this.shell, super.key});

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final index = shell.currentIndex;

    // A place taken off the bar still has its branch; it is reached from More,
    // so that is what the bar lights up while it is open.
    final offBar = ref.watch(lookProvider.select((look) => look.offBar));
    final onBar = [
      for (final place in AppDestination.values)
        if (!offBar.contains(place.route)) place,
    ];
    final here = AppDestination.values[index];
    final underMore = !onBar.contains(here);

    // While garments are being picked out the wardrobe takes over the bottom of
    // the screen with its own action, and a second bar under it would be two
    // rows of buttons about different things.
    final selecting =
        index == AppDestination.wardrobe.index &&
        ref.watch(wardrobeSelectionProvider).isNotEmpty;

    // Read here, above the Scaffold, where the keyboard's inset is still whole.
    // The bar goes while the keyboard is up: with the shell resizing for it, the
    // body ends at the top of the keys, and a bar left on screen would float on
    // them. The screens inside then see no inset of their own and lay out
    // against the real bottom edge, so a composer sits directly on the keyboard.
    final typing = MediaQuery.viewInsetsOf(context).bottom > 0;

    return CallbackShortcuts(
      bindings: {
        for (
          var shortcut = 0;
          shortcut < onBar.length && shortcut < 9;
          shortcut++
        )
          _numberShortcut(shortcut + 1): () => shell.goBranch(
            onBar[shortcut].index,
            initialLocation: onBar[shortcut] == here,
          ),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _focusWardrobeSearch(ref, shell),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (Navigator.of(context).canPop()) {
            context.pop();
          } else {
            shell.goBranch(0);
          }
        },
      },
      child: PopScope(
        // Back from inside a place pops within it first (the navigator under the
        // shell answers before this is asked). Out of ideas there, Back goes to
        // the first place, and only from the first place does it leave the app.
        canPop: index == 0,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            shell.goBranch(underMore ? AppDestination.more.index : 0);
          }
        },
        child: Scaffold(
          // Swapping the places outright gave no sign of having moved. The slide
          // follows the bar: from the right for a place further along it.
          body: LayoutBuilder(
            builder: (context, constraints) {
              final desktop = isDesktopShellWidth(constraints.maxWidth);
              final content = WashWatch(
                child: _Place(index: index, child: shell),
              );
              if (!desktop) return content;
              return Row(
                children: [
                  if (!selecting && !typing)
                    ResponsiveDestinationNavigation(
                      items: onBar,
                      selected: onBar.indexOf(
                        underMore ? AppDestination.more : here,
                      ),
                      desktop: true,
                      onSelected: (selected) => shell.goBranch(
                        onBar[selected].index,
                        initialLocation: onBar[selected] == here,
                      ),
                    ),
                  Expanded(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1500),
                        child: content,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          bottomNavigationBar: selecting || typing
              ? null
              : LayoutBuilder(
                  builder: (context, constraints) {
                    if (isDesktopShellWidth(constraints.maxWidth)) {
                      return const SizedBox.shrink();
                    }
                    return RinseNavBar(
                      // A fifth of a 320 dp phone is room for "Wardrobe" at
                      // about the normal type size and not beyond: the
                      // label would break inside the word. The bar's labels stop
                      // growing there (the rest of the app keeps going), as
                      // Material's own guidance for a bottom bar has it.
                      bar: MediaQuery.withClampedTextScaling(
                        maxScaleFactor: _maxBarTextScale,
                        child: ResponsiveDestinationNavigation(
                          items: onBar,
                          selected: onBar.indexOf(
                            underMore ? AppDestination.more : here,
                          ),
                          desktop: false,
                          onSelected: (selected) => shell.goBranch(
                            onBar[selected].index,
                            initialLocation: onBar[selected] == here,
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

void _focusWardrobeSearch(WidgetRef ref, StatefulNavigationShell shell) {
  shell.goBranch(AppDestination.wardrobe.index);
  ref.read(wardrobeSearchRequestProvider.notifier).state++;
}

SingleActivator _numberShortcut(int number) => SingleActivator(
  LogicalKeyboardKey(LogicalKeyboardKey.digit0.keyId + number),
  control: true,
);

/// The wide layout keeps destinations visible beside a bounded work area.
class ResponsiveDestinationNavigation extends StatelessWidget {
  const ResponsiveDestinationNavigation({
    required this.items,
    required this.selected,
    required this.onSelected,
    required this.desktop,
    super.key,
  });

  final List<AppDestination> items;
  final int selected;
  final ValueChanged<int> onSelected;
  final bool desktop;

  @override
  Widget build(BuildContext context) {
    if (!desktop) {
      return NavigationBar(
        selectedIndex: selected,
        onDestinationSelected: onSelected,
        destinations: [
          for (final item in items)
            NavigationDestination(
              icon: Icon(item.icon),
              selectedIcon: Icon(item.selectedIcon),
              label: item.label,
            ),
        ],
      );
    }
    final extended = MediaQuery.sizeOf(context).width >= 1180;
    return NavigationRail(
      minWidth: 88,
      minExtendedWidth: 190,
      extended: extended,
      selectedIndex: selected,
      onDestinationSelected: onSelected,
      labelType: extended
          ? NavigationRailLabelType.none
          : NavigationRailLabelType.all,
      destinations: [
        for (final item in items)
          NavigationRailDestination(
            icon: Icon(item.icon),
            selectedIcon: Icon(item.selectedIcon),
            label: Text(item.label),
          ),
      ],
    );
  }
}

/// Brings a place in from the side of the bar it is on.
class _Place extends StatefulWidget {
  const _Place({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_Place> createState() => _PlaceState();
}

class _PlaceState extends State<_Place> {
  double _side = 1;

  @override
  void didUpdateWidget(_Place old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index) _side = widget.index > old.index ? 1 : -1;
  }

  @override
  Widget build(BuildContext context) => Arrive(
    trigger: widget.index,
    from: Offset(0.04 * _side, 0),
    child: widget.child,
  );
}
