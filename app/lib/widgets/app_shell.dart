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

/// Where the bar along the bottom becomes a rail down the side.
const desktopShellBreakpoint = 900.0;

/// Less than this and there is no room for a column of labelled places. A large
/// phone on its side is wide enough for the rail and nowhere near tall enough,
/// and it keeps the bar it has always had.
const _desktopShellMinHeight = 500.0;

bool isDesktopShell(Size window) =>
    window.width >= desktopShellBreakpoint &&
    window.height >= _desktopShellMinHeight;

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

    final desktop = isDesktopShell(MediaQuery.sizeOf(context));
    final selected = onBar.indexOf(underMore ? AppDestination.more : here);

    void go(AppDestination place) {
      // The rail stays while garments are being picked out, which the bar does
      // not, so leaving has to put them down: the count would otherwise still
      // be there on the way back, with nobody remembering why.
      if (selecting && place != here) {
        ref.read(wardrobeSelectionProvider.notifier).state = const {};
      }
      // The place you are in: back to its first screen.
      shell.goBranch(place.index, initialLocation: place == here);
    }

    final content = WashWatch(
      child: _Place(index: index, child: shell),
    );

    return CallbackShortcuts(
      bindings: {
        for (final (at, place) in onBar.indexed)
          _numberShortcut(at + 1): () => go(place),
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): () =>
            _focusWardrobeSearch(ref, shell),
        const SingleActivator(LogicalKeyboardKey.escape): () {
          // Out of the field first, then out of picking garments, and only then
          // the same as Back.
          final focus = FocusManager.instance.primaryFocus;
          if (focus?.context?.findAncestorWidgetOfExactType<EditableText>() !=
              null) {
            focus!.unfocus();
          } else if (selecting) {
            ref.read(wardrobeSelectionProvider.notifier).state = const {};
          } else {
            GoRouter.of(context).routerDelegate.popRoute();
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
          body: desktop
              ? Row(
                  children: [
                    ResponsiveDestinationNavigation(
                      items: onBar,
                      selected: selected,
                      desktop: true,
                      onSelected: (at) => go(onBar[at]),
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
                )
              : content,
          bottomNavigationBar: desktop || selecting || typing
              ? null
              : RinseNavBar(
                  // A fifth of a 320 dp phone is room for "Wardrobe" at
                  // about the normal type size and not beyond: the
                  // label would break inside the word. The bar's labels stop
                  // growing there (the rest of the app keeps going), as
                  // Material's own guidance for a bottom bar has it.
                  bar: MediaQuery.withClampedTextScaling(
                    maxScaleFactor: _maxBarTextScale,
                    child: ResponsiveDestinationNavigation(
                      items: onBar,
                      selected: selected,
                      desktop: false,
                      onSelected: (at) => go(onBar[at]),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

void _focusWardrobeSearch(WidgetRef ref, StatefulNavigationShell shell) {
  final request = ref.read(wardrobeSearchRequestProvider.notifier);
  shell.goBranch(AppDestination.wardrobe.index);
  // Once the wardrobe is there to be told.
  WidgetsBinding.instance.addPostFrameCallback((_) => request.state++);
  WidgetsBinding.instance.scheduleFrame();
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
      // Large text makes the places taller than a short window.
      scrollable: true,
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
