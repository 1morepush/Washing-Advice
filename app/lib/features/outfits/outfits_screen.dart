/// Something to wear.
///
/// The screen's job is to make the reasoning visible. A suggestion with no
/// explanation is either obeyed blindly or ignored, and both are worse than
/// one the user can disagree with — so every card carries the reasons the core
/// gave for it, in the core's own words.
///
/// Two tabs: Ideas, and Saved. Ideas holds both of the app's sources of outfit,
/// the ones it builds from the wardrobe and the ones a model proposes, under a
/// single occasion and season. They sit in separate, headed sections and every
/// card is labelled with where it came from (`outfit_source.dart`), because the
/// label is what stops a model's taste passing as arithmetic.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/rinse_kit.dart';
import 'outfit_controller.dart';
import 'outfit_pieces.dart';
import 'outfit_source.dart';
import 'saved_outfits.dart';
import '../weather/weather_providers.dart';
import 'stylist_section.dart';
import 'weather_strip.dart';
import '../../widgets/motion.dart';
import '../history/wear_log.dart';
import '../../widgets/wide_layout.dart';

/// The two views of "what to wear", in the order they are shown.
///
/// Named rather than left as tab indices, which is not fussiness: the router
/// addressed the saved outfits as `initialTab: 1` and adding a tab in front of
/// it silently pointed that link somewhere else. A name cannot drift.
enum OutfitsTab { ideas, saved }

class OutfitsScreen extends ConsumerWidget {
  const OutfitsScreen({this.initialTab = OutfitsTab.ideas, super.key});

  /// Which tab to open on.
  ///
  /// A parameter rather than internal state so `/outfits/saved` is a real
  /// address. That is the same reason every other screen is addressable: it
  /// makes the app drivable from a browser, which is how it gets screenshotted
  /// without an emulator — and it means a link to someone's saved outfits is a
  /// link, not an instruction to tap twice.
  final OutfitsTab initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final suggestions = ref.watch(outfitSuggestionsProvider);
    final request = ref.watch(outfitRequestProvider);
    final shared = sharedWeatherReasons(suggestions.valueOrNull ?? const []);

    return DefaultTabController(
      length: OutfitsTab.values.length,
      initialIndex: initialTab.index,
      child: Scaffold(
        appBar: ReadableAppBar(
          title: const Text('Outfits'),
          width: wideWidth,
          bottom: _Tabs(wide: isWide(context)),
        ),
        body: TabBarView(
          children: [
            Column(
              children: [
                // One filter for both sources. The stylist reads the same
                // request, so the occasion chosen here is the one it is asked
                // about, and changing it changes both sections.
                _OccasionBar(
                  selected: request.occasion,
                  onChanged: (occasion) => ref
                      .read(outfitRequestProvider.notifier)
                      .update((r) => _copy(r, occasion: occasion)),
                ),
                // Directly under the occasion: everything that shapes the ideas
                // is in one place. Inside the Ideas tab, because none of it
                // means anything for saved outfits.
                _Options(
                  request: request,
                  onChanged: (updated) =>
                      ref.read(outfitRequestProvider.notifier).state = updated,
                ),
                Expanded(
                  // Pull to refresh re-reads the weather; the ideas are
                  // recomputed from it. Without a city there is nothing to
                  // refresh and the gesture is a harmless no-op.
                  child: Arrive(
                    trigger: (request, ref.watch(ignoreWeatherProvider)),
                    child: RefreshIndicator(
                      onRefresh: () async {
                        refreshWeather(ref);
                        await ref.read(forecastProvider.future);
                      },
                      child: ReadableList(
                        // Always scrollable so the gesture works on a short list.
                        physics: const AlwaysScrollableScrollPhysics(),
                        width: wideWidth,
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                        children: [
                          WeatherStrip(reasons: shared),
                          const SizedBox(height: 8),
                          const SourceHeader(OutfitSource.wardrobe),
                          ...suggestions.when(
                            loading: () => const [
                              SectionNote(
                                icon: Icons.style_outlined,
                                busy: true,
                                title: 'Putting outfits together…',
                              ),
                            ],
                            error: (error, _) => [
                              SectionNote(
                                icon: Icons.error_outline,
                                title: 'Could not suggest an outfit',
                                detail:
                                    'Something went wrong reading your wardrobe. '
                                    'It is still on this device — try again, and '
                                    'if it keeps happening the detail below is '
                                    'what to report.',
                                technical: '$error',
                              ),
                            ],
                            data: (list) => list.isEmpty
                                ? [_Empty(occasion: request.occasion)]
                                : [
                                    CardColumns(
                                      // A card has its own space beneath it.
                                      gap: 0,
                                      children: [
                                        for (final suggestion in list)
                                          _SuggestionCard(
                                            suggestion: suggestion,
                                            occasion: request.occasion,
                                            alreadySaid: shared,
                                          ),
                                      ],
                                    ),
                                  ],
                          ),
                          // After the outfits, not before them: worth knowing,
                          // but not worth pushing the first outfit off a phone.
                          const WeatherGaps(),
                          const SourceCaption(OutfitSource.wardrobe),
                          const SizedBox(height: 16),
                          const StylistSection(),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SavedOutfitsTab(),
          ],
        ),
      ),
    );
  }
}

/// The two tabs: half the screen each on a phone, and words at the start of the
/// page in a window too wide for halves.
class _Tabs extends StatelessWidget implements PreferredSizeWidget {
  const _Tabs({required this.wide});

  final bool wide;

  static const _tabs = [Tab(text: 'Ideas'), Tab(text: 'Saved')];

  @override
  Size get preferredSize => const TabBar(tabs: _tabs).preferredSize;

  @override
  Widget build(BuildContext context) => wide
      ? const ReadableBody(
          width: wideWidth,
          child: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            padding: EdgeInsets.symmetric(horizontal: 16),
            labelPadding: EdgeInsetsDirectional.only(end: 32),
            tabs: _tabs,
          ),
        )
      : const TabBar(tabs: _tabs);
}

/// The weather reasons every one of [suggestions] gives, in order.
///
/// "Cool and rainy: a jacket and closed shoes" is about the day, not about an
/// outfit, and on five cards running it is read once and skipped four times.
/// Said once above them, it leaves each card the room for what is its own. A
/// single suggestion keeps its reasons: there is nothing to repeat.
@visibleForTesting
List<String> sharedWeatherReasons(List<OutfitSuggestion> suggestions) =>
    suggestions.length < 2
    ? const []
    : [
        for (final reason in suggestions.first.weatherReasons)
          if (suggestions.every((s) => s.weatherReasons.contains(reason)))
            reason,
      ];

/// `OutfitRequest` has no `copyWith`, deliberately — it is a request, not an
/// entity, and the core has no use for one. The screen does, so it lives here.
OutfitRequest _copy(
  OutfitRequest request, {
  Occasion? occasion,
  Season? season,
  bool? includeOuterwear,
}) => OutfitRequest(
  occasion: occasion ?? request.occasion,
  season: season ?? request.season,
  count: request.count,
  includeOuterwear: includeOuterwear ?? request.includeOuterwear,
  includeFootwear: request.includeFootwear,
  mustInclude: request.mustInclude,
  exclude: request.exclude,
);

class _OccasionBar extends StatelessWidget {
  const _OccasionBar({required this.selected, required this.onChanged});

  final Occasion selected;
  final ValueChanged<Occasion> onChanged;

  @override
  Widget build(BuildContext context) => _ChipRow(
    minHeight: 56,
    children: [
      for (final occasion in Occasion.values)
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(occasion.label),
            selected: occasion == selected,
            onSelected: (_) => onChanged(occasion),
          ),
        ),
    ],
  );
}

/// One line of chips that scrolls sideways when it must. At least [minHeight]
/// tall, and taller when the text is: a fixed height cut large letters off.
class _ChipRow extends StatelessWidget {
  const _ChipRow({required this.minHeight, required this.children});

  final double minHeight;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ReadableBody(
    width: wideWidth,
    child: SizedBox(
      width: double.infinity,
      child: FadedEdges(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Row(children: children),
          ),
        ),
      ),
    ),
  );
}

class _SuggestionCard extends ConsumerWidget {
  const _SuggestionCard({
    required this.suggestion,
    required this.occasion,
    required this.alreadySaid,
  });

  final OutfitSuggestion suggestion;
  final Occasion occasion;

  /// Weather reasons given once above the list, so not repeated here.
  final List<String> alreadySaid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final weather = [
      for (final reason in suggestion.weatherReasons)
        if (!alreadySaid.contains(reason)) reason,
    ];

    return OutfitCard(
      source: OutfitSource.wardrobe,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OutfitPieces(items: suggestion.items),
          if (suggestion.reasons.isNotEmpty || weather.isNotEmpty) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: context.rinse.lineSoft),
            const SizedBox(height: 14),
            // The weather reason leads: it is the one that is true today and
            // not yesterday. Two of each at most, so that a wet day cannot
            // push out why these pieces go together.
            for (final reason in [
              ...weather.take(2),
              ...suggestion.reasons.take(weather.isEmpty ? 3 : 2),
            ])
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      weather.contains(reason)
                          ? Icons.wb_cloudy_outlined
                          : Icons.check_circle,
                      size: 18,
                      color: theme.colorScheme.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(reason, style: theme.textTheme.bodyMedium),
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: 8),
          // A `Wrap`, not a `Row`. Both labels are words rather than bare
          // icons on purpose — "bookmark" and "checkroom" are not glyphs
          // anyone reads the same way — but two labelled buttons stop
          // fitting a narrow phone's card once the system text size is
          // turned up, which is an ordinary setting rather than an exotic
          // one. In a `Row` that overflowed; here the second button drops
          // to its own line instead.
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                // Saving and wearing are different acts, and both are offered.
                // "I like this, keep it" is not "I am wearing it today", and
                // collapsing them would make the wear count on a saved outfit
                // mean nothing.
                FilledButton.tonalIcon(
                  onPressed: () async {
                    final name = await askForOutfitName(
                      context,
                      title: 'Save this outfit',
                    );
                    if (name == null || !context.mounted) return;

                    final saved = await ref
                        .read(outfitControllerProvider)
                        .saveSuggestion(
                          suggestion,
                          name: name,
                          occasion: occasion,
                        );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Saved as ${saved.name}.')),
                    );
                  },
                  icon: const Icon(Icons.bookmark_border, size: 18),
                  label: const Text('Save'),
                ),
                // What closes the loop. Recording an outfit as worn is the only
                // way the app finds out its suggestion was any good, and every
                // such record teaches the builder a pairing it did not know.
                FilledButton.icon(
                  onPressed: () => wearWithUndo(
                    context,
                    ids: suggestion.itemIds,
                    action: () => ref
                        .read(outfitControllerProvider)
                        .wearItems(suggestion.itemIds, occasion: occasion.name),
                  ),
                  icon: const Icon(Icons.checkroom_outlined, size: 18),
                  label: const Text('Wearing this'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Season, layer and weather: the rest of what shapes the ideas.
class _Options extends ConsumerWidget {
  const _Options({required this.request, required this.onChanged});

  final OutfitRequest request;
  final ValueChanged<OutfitRequest> onChanged;

  static String _name(Season season) =>
      season == Season.allSeason ? 'Any season' : season.label;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _ChipRow(
    minHeight: 48,
    children: [
      for (final control in [
        MenuAnchor(
          menuChildren: [
            for (final season in Season.values)
              MenuItemButton(
                onPressed: () => onChanged(_copy(request, season: season)),
                child: Text(_name(season)),
              ),
          ],
          builder: (context, menu, _) => ActionChip(
            tooltip: 'Choose a season',
            label: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_name(request.season)),
                const Icon(Icons.arrow_drop_down, size: 20),
              ],
            ),
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          ),
        ),
        FilterChip(
          label: const Text('With a layer'),
          selected: request.includeOuterwear,
          onSelected: (on) => onChanged(_copy(request, includeOuterwear: on)),
        ),
        // Only when there is weather to ignore.
        if (ref.watch(weatherViewProvider) is WeatherReady)
          FilterChip(
            label: const Text('Ignore the weather'),
            selected: ref.watch(ignoreWeatherProvider),
            onSelected: (on) =>
                ref.read(ignoreWeatherProvider.notifier).state = on,
          ),
      ])
        Padding(padding: const EdgeInsets.only(right: 8), child: control),
    ],
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.occasion});

  final Occasion occasion;

  @override
  Widget build(BuildContext context) => SectionNote(
    icon: Icons.style_outlined,
    title: 'Nothing for ${occasion.label.toLowerCase()} yet',
    // Naming the actual requirement, rather than "no results". An
    // outfit needs both halves, and someone with only tops catalogued
    // should be told that instead of left guessing.
    detail:
        'An outfit needs a top and a bottom, or a one-piece. Add more '
        'to your wardrobe, or tag things for this occasion if the '
        'defaults do not match how you dress.',
  );
}
