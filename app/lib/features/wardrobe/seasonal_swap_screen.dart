/// Seasonal swap: pack away what the season does not need, bring back what
/// it does, in one go.
///
/// Opened from More, or from the Wardrobe's card when the week's weather says
/// the season has turned. Which way to swap starts from the forecast when
/// there is one (the core's [swapSeasonFor]) and from the time of year when
/// there is not, and either way can be switched. What would move is the
/// core's [planSwap]; every garment has a tick, so one jumper can stay out.
///
/// A packed-away garment is still owned: it leaves the everyday Wardrobe and
/// the outfit ideas, and waits under "Packed away" on the Wardrobe.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../widgets/back_navigation.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/status_message.dart';
import '../history/undo.dart';
import '../laundry/laundry_controller.dart';
import '../weather/weather_providers.dart';
import '../../widgets/wide_layout.dart';

/// The swap the week's weather suggests, or null without a forecast or when
/// the week sits between the seasons.
final suggestedSwapSeasonProvider = Provider<SwapSeason?>((ref) {
  final view = ref.watch(weatherViewProvider);
  if (view is! WeatherReady) return null;
  return swapSeasonFor([
    for (final day in view.forecast.days) day.weather.feelsLikeHighC,
  ]);
});

/// The direction to start the screen in: the forecast's, else the time of
/// year's, read for the northern hemisphere, where the app's users are.
SwapSeason defaultSwapSeason(SwapSeason? suggested, DateTime now) =>
    suggested ??
    (now.month >= 9 || now.month <= 2 ? SwapSeason.cold : SwapSeason.warm);

class SeasonalSwapScreen extends ConsumerStatefulWidget {
  const SeasonalSwapScreen({super.key});

  @override
  ConsumerState<SeasonalSwapScreen> createState() => _SeasonalSwapScreenState();
}

class _SeasonalSwapScreenState extends ConsumerState<SeasonalSwapScreen> {
  SwapSeason? _season;

  /// Garments the person has unticked, by id.
  final Set<ItemId> _left = {};
  bool _moving = false;

  Future<void> _swap(SwapPlan plan) async {
    setState(() => _moving = true);
    final messenger = ScaffoldMessenger.of(context);
    final pack = [
      for (final item in plan.packAway)
        if (!_left.contains(item.id)) item.id,
    ];
    final back = [
      for (final item in plan.bringBack)
        if (!_left.contains(item.id)) item.id,
    ];
    final laundry = ref.read(laundryControllerProvider);
    final said = [
      if (pack.isNotEmpty) 'Packed away ${_things(pack.length)}',
      if (back.isNotEmpty) 'brought back ${_things(back.length)}',
    ].join(', ').replaceFirstMapped(RegExp('^.'), (m) => m[0]!.toUpperCase());
    try {
      await withUndo(
        context,
        ids: [...pack, ...back],
        action: () async {
          await laundry.move(pack, LifecycleState.stored);
          await laundry.move(back, LifecycleState.active);
        },
        message: () => '$said.',
      );
      _left.clear();
    } on Object {
      // Whatever did move has left the lists; the rest can be tried again.
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text("The swap couldn't be finished. Try again."),
          ),
        );
    }
    if (mounted) setState(() => _moving = false);
  }

  @override
  Widget build(BuildContext context) {
    final suggested = ref.watch(suggestedSwapSeasonProvider);
    final season = _season ?? defaultSwapSeason(suggested, DateTime.now());
    final owned = ref.watch(ownedItemsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: ReadableAppBar(
        width: twoPaneWidth,
        leading: backLeading(context, '/more'),
        title: const AppBarTitle('Seasonal swap'),
      ),
      body: owned.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => StatusMessage.failure(
          title: 'Could not read your wardrobe',
          error: error,
        ),
        data: (items) {
          final plan = planSwap(items, season);
          final chosen = [
            ...plan.packAway,
            ...plan.bringBack,
          ].where((item) => !_left.contains(item.id)).length;

          return SafeArea(
            top: false,
            child: ReadableList(
              width: twoPaneWidth,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                CappedWidth(
                  width: 420,
                  child: SegmentedButton<SwapSeason>(
                    segments: const [
                      ButtonSegment(
                        value: SwapSeason.cold,
                        icon: Icon(Icons.ac_unit),
                        label: Text('Getting colder'),
                      ),
                      ButtonSegment(
                        value: SwapSeason.warm,
                        icon: Icon(Icons.wb_sunny_outlined),
                        label: Text('Getting warmer'),
                      ),
                    ],
                    selected: {season},
                    onSelectionChanged: (picked) => setState(() {
                      _season = picked.single;
                      _left.clear();
                    }),
                  ),
                ),
                const SizedBox(height: 12),
                Prose(
                  child: Text(
                    suggested == null
                        ? 'Garments with seasons set move by those; otherwise '
                              'only the obvious ones do: shorts and sandals, '
                              'coats and heavy knits.'
                        : suggested == SwapSeason.cold
                        ? 'The week ahead is cold. Garments with seasons set '
                              'move by those; otherwise only the obvious ones.'
                        : 'The week ahead is warm. Garments with seasons set '
                              'move by those; otherwise only the obvious ones.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (plan.isEmpty)
                  CappedWidth(
                    child: RinseCard(
                      child: Text(
                        'Nothing to swap for ${season.label.toLowerCase()}. To '
                        'include a garment, set its seasons on its edit page.',
                      ),
                    ),
                  )
                else ...[
                  CardColumns(
                    gap: 0,
                    maxColumns: 2,
                    columnOf: (index, _) => index,
                    children: [
                      if (plan.packAway.isNotEmpty)
                        _Group(
                          title: 'Pack away (${plan.packAway.length})',
                          items: plan.packAway,
                          left: _left,
                          onToggle: _toggle,
                        ),
                      if (plan.bringBack.isNotEmpty)
                        _Group(
                          title: 'Bring back (${plan.bringBack.length})',
                          items: plan.bringBack,
                          left: _left,
                          onToggle: _toggle,
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ButtonGroup(
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('swap'),
                        onPressed: chosen == 0 || _moving
                            ? null
                            : () => _swap(plan),
                        icon: const Icon(Icons.swap_vert),
                        label: Text('Swap ${_things(chosen)}'),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  void _toggle(ItemId id) => setState(() {
    if (!_left.remove(id)) _left.add(id);
  });
}

String _things(int count) => count == 1 ? '1 thing' : '$count things';

class _Group extends StatelessWidget {
  const _Group({
    required this.title,
    required this.items,
    required this.left,
    required this.onToggle,
  });

  final String title;
  final List<WardrobeItem> items;
  final Set<ItemId> left;
  final void Function(ItemId id) onToggle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: GroupCard(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Text(title, style: groupHeadingStyle(context)),
        ),
        for (final item in items)
          CheckboxListTile(
            value: !left.contains(item.id),
            onChanged: (_) => onToggle(item.id),
            secondary: ItemThumbnail(item: item, size: 44),
            title: Text(item.name),
            subtitle: Text(item.type.value.label),
          ),
      ],
    ),
  );
}
