/// The demo banner and dismissible "Things to try" tour.
///
/// Placed above the routed app inside `MaterialApp.router`'s `builder` so it
/// claims its own vertical space and never covers an app bar, floating button,
/// or bottom navigation bar at any viewport width.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/providers.dart';

/// Repository source link shown in the demo banner.
final Uri demoSourceUrl = Uri.parse(
  'https://github.com/1morepush/Washing-Advice',
);

/// One highlight surfaced in the "Things to try" tour.
class DemoTourStop {
  const DemoTourStop({
    required this.icon,
    required this.title,
    required this.description,
    required this.route,
  });

  final IconData icon;
  final String title;
  final String description;
  final String route;
}

/// Curated stops showcasing the main screens and deterministic core logic.
const demoTourStops = <DemoTourStop>[
  DemoTourStop(
    icon: Icons.checkroom_outlined,
    title: 'Wardrobe & label status',
    description:
        'Browse 25+ sample garments with cutouts, grouped socks, filters, and '
        'items waiting for a care label scan.',
    route: '/',
  ),
  DemoTourStop(
    icon: Icons.local_laundry_service_outlined,
    title: 'Laundry piles & wash plan',
    description:
        'See how dirty items sort into exact Bosch programmes, temperatures, '
        'spins, and dye-bleed warnings — plus a drying outlook.',
    route: '/laundry',
  ),
  DemoTourStop(
    icon: Icons.wb_sunny_outlined,
    title: 'Today view',
    description:
        'Weather, today’s outfit idea, running washes, and drying status on '
        'one screen.',
    route: '/today',
  ),
  DemoTourStop(
    icon: Icons.auto_awesome_outlined,
    title: 'Outfits & Stylist',
    description:
        'Weather-aware deterministic outfit pairings, saved outfits, and a '
        'canned Stylist run vetted against the wardrobe.',
    route: '/outfits',
  ),
  DemoTourStop(
    icon: Icons.water_drop_outlined,
    title: 'Stain safety vetting',
    description:
        'Open the wool jumper’s stain check to watch a proposed bleach soak '
        'get blocked by deterministic safety rules.',
    route: '/item/demo-jumper/stain',
  ),
  DemoTourStop(
    icon: Icons.sell_outlined,
    title: 'Sell & price evidence',
    description:
        'Explore a draft with comparable sales and Depop fee math, a listing '
        'due for a refresh, and a completed sale.',
    route: '/sell',
  ),
  DemoTourStop(
    icon: Icons.calendar_month_outlined,
    title: 'Wear calendar',
    description:
        'Two months of relative wear history ending today, with multi-piece '
        'outfits and per-day logs.',
    route: '/calendar',
  ),
  DemoTourStop(
    icon: Icons.insights_outlined,
    title: 'Insights & readiness',
    description:
        'Fabric breakdown, care readiness score, unworn garments, and spend '
        'kept separate by currency.',
    route: '/insights',
  ),
  DemoTourStop(
    icon: Icons.auto_stories_outlined,
    title: 'Year in review',
    description:
        'Most-worn pieces, lowest cost per wear, and idle items drawn from '
        'the append-only event log.',
    route: '/year',
  ),
  DemoTourStop(
    icon: Icons.build_outlined,
    title: 'Repairs & wear tracking',
    description:
        'See how reported pilling and a broken fastener surface mending steps '
        'and gentler care.',
    route: '/repairs',
  ),
  DemoTourStop(
    icon: Icons.luggage_outlined,
    title: 'Packing planner',
    description:
        'Trip packing arithmetic paired with hand-wash and colour-separation '
        'notes.',
    route: '/packing',
  ),
  DemoTourStop(
    icon: Icons.chat_bubble_outline,
    title: 'Ask (canned demo reply)',
    description:
        'Try asking about the jumper or red shirt; replies use your sample '
        'wardrobe without calling a server.',
    route: '/ask',
  ),
];

/// Slim top banner announcing the demo plus an optional dismissible tour strip.
class DemoBanner extends ConsumerWidget {
  const DemoBanner({
    required this.showTourStrip,
    required this.onDismissTourStrip,
    required this.onOpenTour,
    required this.onReset,
    required this.onNavigate,
    super.key,
  });

  final bool showTourStrip;
  final VoidCallback onDismissTourStrip;
  final VoidCallback onOpenTour;
  final VoidCallback onReset;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final background = dark ? const Color(0xFF1A2A3B) : const Color(0xFF163A5F);
    const foreground = Color(0xFFF4F8FC);
    final stripBg = scheme.secondaryContainer;
    final stripFg = scheme.onSecondaryContainer;

    return Material(
      color: background,
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.science_outlined,
                        size: 14,
                        color: foreground,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Demo: sample wardrobe, resets on reload',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _BannerAction(
                        label: 'Tour',
                        onPressed: onOpenTour,
                        foreground: foreground,
                      ),
                      _BannerAction(
                        label: 'Source',
                        onPressed: () =>
                            ref.read(linkOpenerProvider).open(demoSourceUrl),
                        foreground: foreground,
                      ),
                      _BannerAction(
                        label: 'Reset',
                        onPressed: onReset,
                        foreground: foreground,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (showTourStrip)
              Container(
                color: stripBg,
                padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            'Things to try:',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: stripFg,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          _QuickJump(
                            label: 'Laundry',
                            onTap: () {
                              onDismissTourStrip();
                              onNavigate('/laundry');
                            },
                          ),
                          _QuickJump(
                            label: 'Stain safety',
                            onTap: () {
                              onDismissTourStrip();
                              onNavigate('/item/demo-jumper/stain');
                            },
                          ),
                          _QuickJump(
                            label: 'Sell',
                            onTap: () {
                              onDismissTourStrip();
                              onNavigate('/sell');
                            },
                          ),
                          _QuickJump(label: 'See all', onTap: onOpenTour),
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: onDismissTourStrip,
                      icon: Icon(Icons.close, size: 16, color: stripFg),
                      tooltip: 'Dismiss tour',
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 28,
                        minHeight: 28,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BannerAction extends StatelessWidget {
  const _BannerAction({
    required this.label,
    required this.onPressed,
    required this.foreground,
  });

  final String label;
  final VoidCallback onPressed;
  final Color foreground;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: foreground,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      minimumSize: const Size(0, 26),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      textStyle: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontWeight: FontWeight.w800,
        decoration: TextDecoration.underline,
        decorationColor: foreground.withValues(alpha: 0.7),
      ),
    ),
    child: Text(label),
  );
}

class _QuickJump extends StatelessWidget {
  const _QuickJump({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
    label: Text(label),
    onPressed: onTap,
    visualDensity: const VisualDensity(horizontal: -2, vertical: -4),
    padding: const EdgeInsets.symmetric(horizontal: 4),
    labelStyle: Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
  );
}

/// In-tree tour panel rendered inside `MaterialApp.router`'s `builder` so it
/// needs no `Navigator` ancestor and works above every route.
class DemoTourOverlay extends StatelessWidget {
  const DemoTourOverlay({
    required this.onClose,
    required this.onNavigate,
    required this.onReset,
    super.key,
  });

  final VoidCallback onClose;
  final ValueChanged<String> onNavigate;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final size = MediaQuery.sizeOf(context);
    final maxWidth = size.width < 560 ? size.width - 24 : 520.0;
    final maxHeight = (size.height * 0.82).clamp(240.0, 640.0);

    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onClose,
            child: const ColoredBox(color: Color(0x66000000)),
          ),
        ),
        Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth,
              maxHeight: maxHeight,
            ),
            child: Material(
              color: scheme.surface,
              elevation: 8,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Things to try in the demo',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          IconButton(
                            onPressed: onClose,
                            icon: const Icon(Icons.close),
                            tooltip: 'Close tour',
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                      child: Text(
                        'Everything runs in memory with sample data — no '
                        'backend or AI calls, and nothing touches your real '
                        'wardrobe.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const Divider(height: 1),
                    Flexible(
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: demoTourStops.length,
                        itemBuilder: (context, index) {
                          final stop = demoTourStops[index];
                          return ListTile(
                            leading: Icon(stop.icon),
                            title: Text(
                              stop.title,
                              style: theme.textTheme.bodyLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(stop.description),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              onClose();
                              onNavigate(stop.route);
                            },
                          );
                        },
                      ),
                    ),
                    const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () {
                                onClose();
                                onReset();
                              },
                              icon: const Icon(Icons.restart_alt, size: 18),
                              label: const Text('Reset sample wardrobe'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Modal sheet listing the best demo screens to jump straight into.
Future<void> showDemoTourSheet({
  required BuildContext context,
  required ValueChanged<String> onNavigate,
  required VoidCallback onReset,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.92,
          builder: (_, controller) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Things to try in the demo',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Everything runs in memory with sample data — no backend '
                      'or AI calls, and nothing touches your real wardrobe.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.builder(
                  controller: controller,
                  itemCount: demoTourStops.length,
                  itemBuilder: (context, index) {
                    final stop = demoTourStops[index];
                    return ListTile(
                      leading: Icon(stop.icon),
                      title: Text(
                        stop.title,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      subtitle: Text(stop.description),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.of(sheetContext).pop();
                        onNavigate(stop.route);
                      },
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onReset();
                  },
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reset sample wardrobe'),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
