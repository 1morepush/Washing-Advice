/// Navigation.
///
/// Routes are addressable by URL, which is not decoration: it makes the whole
/// app reachable from a browser, so screens can be driven and screenshotted in
/// CI without an emulator. `/item/abc` opens that item directly.
library;

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../features/buy/buy_screen.dart';
import '../features/calendar/calendar_day_screen.dart';
import '../features/calendar/calendar_screen.dart';
import '../features/calendar/calendar_words.dart' show parseDateSlug;
import '../features/chat/chat_screen.dart';
import '../features/insights/insights_screen.dart';
import '../features/laundry/laundry_screen.dart';
import '../features/laundry/worn_today_photo_screen.dart';
import '../features/laundry/worn_today_screen.dart';
import '../features/more/more_screen.dart';
import '../features/onboarding/server_nudge.dart' show serverSetupRoute;
import '../features/onboarding/server_setup_screen.dart';
import '../features/onboarding/welcome_screen.dart';
import '../features/outfits/outfits_screen.dart';
import '../features/packing/packing_screen.dart';
import '../features/pile/pile_screen.dart';
import '../features/plan/week_plan_screen.dart';
import '../features/repairs/repairs_screen.dart';
import '../features/scan/bulk_screen.dart';
import '../features/scan/care_tag_screen.dart';
import '../features/scan/retake_screen.dart';
import '../features/scan/scan_screen.dart';
import '../features/scan/spread_screen.dart';
import '../features/scan/worn_photo_screen.dart';
import '../features/sell/listing_editor_screen.dart';
import '../features/sell/post/post_on_depop_screen.dart';
import '../features/sell/new_listing_screen.dart';
import '../features/sell/sell_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/stains/stain_screen.dart';
import '../features/sync/address_bar.dart';
import '../features/sync/link_screen.dart';
import '../features/sync/pairing.dart' show incomingCodeProvider;
import '../features/today/today_screen.dart';
import '../features/wardrobe/seasonal_swap_screen.dart';
import '../features/wardrobe/edit_item_screen.dart';
import '../features/wardrobe/item_detail_screen.dart';
import '../features/wardrobe/mask_editor_screen.dart';
import '../features/wardrobe/wardrobe_screen.dart';
import '../features/year/year_screen.dart';
import 'settings.dart' show liveAppProvider;
import '../widgets/app_shell.dart';
import '../widgets/photo_viewer.dart';

/// Builds the app's router.
///
/// Two kinds of destination. The places the bottom bar can hold are the
/// branches of one `StatefulShellRoute`: each keeps its own stack, and Back
/// from them goes to the first place and then leaves the app. Everything else
/// — a garment, a listing being written, a scan, a stain, Ask, Packing,
/// Insights, Settings — is a top-level route reached with `push`, so it covers
/// the bar and Back returns to where the user was (see
/// `back_navigation.dart`). What is a screen *of* a place, rather than a task
/// of its own, sits inside that place's branch and keeps the bar: Worn Today
/// under Laundry.
///
/// Ask used to be a place of its own and is now one of those tasks, opened
/// from More. Its address is unchanged, so an old `/ask` link still opens the
/// chat.
///
/// [initialLocation] is a parameter so a test can start on the screen it is
/// about, and so a future session restore can reopen where the user left off,
/// rather than every entry point having to navigate from the wardrobe.
GoRouter buildRouter({String initialLocation = '/'}) {
  // Without this, go_router leaves the browser address at whatever `go` last
  // set, however many screens have been pushed since — so after Wardrobe,
  // garment, stain the address still said `/`, and a reload, bookmark or
  // shared link of a pushed screen opened the wrong one. Set here, where
  // every router is built, because it is a process-wide flag that has to be
  // in place before the first one.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  return _router(initialLocation);
}

/// The day a `?day=2026-03-04` asks about, or null for today.
CalendarDate? _day(GoRouterState state) =>
    parseDateSlug(state.uri.queryParameters['day'] ?? '');

/// Sends the demo home from the screens that are about somebody's own device.
String? _liveOnly(BuildContext context, GoRouterState _) =>
    ProviderScope.containerOf(context, listen: false).read(liveAppProvider)
    ? null
    : '/';

/// Takes the code out of a pairing link, wipes the address, and goes to the
/// screen that asks about it. Here rather than in a screen, so that no page is
/// ever open at an address with somebody's sync token in it.
String _receiveCode(BuildContext context, GoRouterState state) {
  replaceAddress(linkRoute);
  final container = ProviderScope.containerOf(context, listen: false);
  if (container.read(liveAppProvider)) {
    container.read(incomingCodeProvider).put(state.pathParameters['code']!);
  }
  return linkRoute;
}

GoRouter _router(String initialLocation) => GoRouter(
  initialLocation: initialLocation,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => AppShell(shell: shell),
      // In the order of the bar: `AppDestination` indexes these.
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/', builder: (_, _) => const WardrobeScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/today', builder: (_, _) => const TodayScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/laundry',
              // The reminder that a wash is done opens on the pile it is in.
              builder: (_, state) => LaundryScreen(
                initialTab: state.uri.queryParameters['pile'] == 'washing'
                    ? 1
                    : 0,
              ),
              routes: [
                // A child of the laundry screen rather than a sibling, so that
                // `go('/laundry/worn')` — which is how a tapped reminder
                // arrives — builds the laundry screen underneath and Back has
                // somewhere to go. From inside the app it is pushed, and the
                // stack is the same.
                GoRoute(
                  path: 'worn',
                  builder: (_, state) => WornTodayScreen(day: _day(state)),
                  routes: [
                    GoRoute(
                      path: 'photo',
                      builder: (_, state) =>
                          WornTodayPhotoScreen(day: _day(state)),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/outfits', builder: (_, _) => const OutfitsScreen()),
            // The same screen opened on its Saved tab, so that tab has an
            // address a browser can be sent to. A sibling and not a child: a
            // child would be pushed over the Ideas screen it is a tab of.
            GoRoute(
              path: '/outfits/saved',
              builder: (_, _) =>
                  const OutfitsScreen(initialTab: OutfitsTab.saved),
            ),
            // The Stylist used to be a destination of its own, and then a tab.
            // It is now a section of Ideas, so an old link lands there.
            GoRoute(path: '/outfits/stylist', redirect: (_, _) => '/outfits'),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/sell', builder: (_, _) => const SellScreen()),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(path: '/more', builder: (_, _) => const MoreScreen()),
          ],
        ),
      ],
    ),
    GoRoute(
      path: '/item/:id',
      builder: (_, state) =>
          ItemDetailScreen(id: ItemId(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/item/:id/edit',
      builder: (_, state) =>
          EditItemScreen(id: ItemId(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/item/:id/retake',
      builder: (_, state) =>
          RetakeScreen(id: ItemId(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/item/:id/mask',
      builder: (_, state) =>
          MaskEditorScreen(id: ItemId(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/item/:id/stain',
      builder: (_, state) =>
          StainScreen(id: ItemId(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/item/:id/care-label',
      builder: (_, state) =>
          CareTagScreen(id: ItemId(state.pathParameters['id']!)),
    ),
    // A route rather than a dialog, so Back, a browser's history and a reload
    // treat the viewer as the screen it is. Top level, like the garment page,
    // so it covers the bar and Back returns to the place it was opened from.
    GoRoute(
      path: '/photo/:id',
      pageBuilder: (context, state) => photoViewerPage(
        context,
        state,
        PhotoViewerScreen(
          id: ItemId(state.pathParameters['id']!),
          page: int.tryParse(state.uri.queryParameters['page'] ?? '') ?? 0,
          offerOpen: state.uri.queryParameters['open'] != '0',
        ),
      ),
    ),
    // Writing a listing is a task of its own, so these cover the bar like the
    // garment page does, and Back returns to the Sell tab. The Sell tab itself is a place on the bar, above.
    GoRoute(path: '/sell/new', builder: (_, _) => const NewListingScreen()),
    // Addresses from when Sell could start from the wardrobe and suggest what
    // had gone a year unworn. Sell stands apart from the wardrobe now, so an
    // old link or bookmark lands on the Sell tab rather than on nothing.
    GoRoute(path: '/sell/from-wardrobe', redirect: (_, _) => '/sell'),
    GoRoute(path: '/sell/unworn', redirect: (_, _) => '/sell'),
    GoRoute(path: '/sell/from-wardrobe/:id', redirect: (_, _) => '/sell'),
    GoRoute(
      path: '/listing/:id',
      builder: (_, state) =>
          ListingEditorScreen(id: ListingId(state.pathParameters['id']!)),
    ),
    GoRoute(
      path: '/listing/:id/post',
      builder: (_, state) =>
          PostOnDepopScreen(id: ListingId(state.pathParameters['id']!)),
    ),
    // Ask was a place on the bar until Sell took its seat. Pushed from More
    // like Packing, and still reachable by its old address.
    GoRoute(path: '/ask', builder: (_, _) => const ChatScreen()),
    GoRoute(path: '/packing', builder: (_, _) => const PackingScreen()),
    // The calendar is top level like Packing. A day is its child, so that a
    // link straight to one builds the month beneath it and Back has somewhere
    // to go; from inside the app it is pushed and the stack is the same.
    GoRoute(
      path: '/calendar',
      builder: (_, _) => const CalendarScreen(),
      routes: [
        GoRoute(
          path: ':date',
          builder: (_, state) =>
              CalendarDayScreen(slug: state.pathParameters['date']!),
        ),
      ],
    ),
    GoRoute(path: '/buy', builder: (_, _) => const BuyScreen()),
    GoRoute(path: '/plan', builder: (_, _) => const WeekPlanScreen()),
    GoRoute(path: '/repairs', builder: (_, _) => const RepairsScreen()),
    GoRoute(path: '/year', builder: (_, _) => const YearScreen()),
    GoRoute(path: '/insights', builder: (_, _) => const InsightsScreen()),
    GoRoute(path: '/swap', builder: (_, _) => const SeasonalSwapScreen()),
    GoRoute(path: '/scan', builder: (_, _) => const ScanScreen()),
    GoRoute(path: '/scan/bulk', builder: (_, _) => const BulkScanScreen()),
    GoRoute(path: '/scan/spread', builder: (_, _) => const SpreadScanScreen()),
    GoRoute(path: '/scan/worn', builder: (_, _) => const WornPhotoScreen()),
    GoRoute(path: '/pile', builder: (_, _) => const PileScreen()),
    // The first-run welcome and what it leads to, and linking a device. A code
    // comes in on the last of these, from a QR code or a link.
    GoRoute(
      path: welcomeRoute,
      redirect: _liveOnly,
      builder: (_, _) => const WelcomeScreen(),
    ),
    GoRoute(
      path: serverSetupRoute,
      redirect: _liveOnly,
      builder: (_, state) => ServerSetupScreen(
        firstRun: state.uri.queryParameters['first'] == '1',
      ),
    ),
    GoRoute(
      path: linkRoute,
      redirect: _liveOnly,
      builder: (_, _) => const LinkScreen(),
    ),
    GoRoute(path: '$linkRoute/:code', redirect: _receiveCode),
    GoRoute(path: '/settings', builder: (_, _) => const SettingsScreen()),
  ],
);
