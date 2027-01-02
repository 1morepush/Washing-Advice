/// A year of getting dressed: what was worn most, what paid for itself, and
/// what hung there.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../widgets/back_navigation.dart';
import '../../widgets/color_dot.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/motion.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/state_view.dart';
import '../../widgets/status_message.dart';
import '../calendar/calendar_words.dart';
import '../sell/list/listing_clock.dart';
import 'year_picture.dart';

/// The years there is anything to say about, newest first.
final wornYearsProvider = FutureProvider<List<int>>(
  (ref) async => yearsWorn(await ref.watch(wearsProvider.future)),
);

final yearReviewProvider = FutureProvider.family<YearReview, int>((
  ref,
  year,
) async {
  final wears = await ref.watch(wearsProvider.future);
  final owned = await ref.watch(ownedItemsProvider.future);
  // What was sold since was still worn, so it is looked up by the wears and
  // not only among what is owned now.
  final worn = await ref.watch(wardrobeRepositoryProvider).byIds({
    for (final wear in wears) wear.itemId,
  });
  return reviewYear(
    year,
    wears: wears,
    items: {
      for (final item in [...worn, ...owned]) item.id: item,
    }.values,
    now: ref.watch(listingClockProvider)(),
  );
});

class YearScreen extends ConsumerStatefulWidget {
  const YearScreen({super.key});

  @override
  ConsumerState<YearScreen> createState() => _YearScreenState();
}

class _YearScreenState extends ConsumerState<YearScreen> {
  int? _chosen;

  @override
  Widget build(BuildContext context) {
    final years = ref.watch(wornYearsProvider);

    return Scaffold(
      appBar: AppBar(
        leading: backLeading(context, '/more'),
        title: const Text('Year in review'),
      ),
      body: ContentSwitch(
        alignment: Alignment.center,
        child: years.when(
          loading: () => const Center(
            key: ValueKey('loading'),
            child: CircularProgressIndicator(),
          ),
          error: (error, _) => StatusMessage.failure(
            key: const ValueKey('error'),
            title: 'Could not look back over your year',
            error: error,
          ),
          data: (years) {
            if (years.isEmpty) {
              return EmptyView(
                key: const ValueKey('empty'),
                icon: Icons.auto_awesome_outlined,
                title: 'Nothing to look back on yet',
                message:
                    'Say what you wore, a few taps a day, and your year builds '
                    'up here.',
                action: FilledButton(
                  onPressed: () => context.go('/laundry/worn'),
                  child: const Text('What did you wear today?'),
                ),
              );
            }
            final year = years.contains(_chosen) ? _chosen! : years.first;
            return ref
                .watch(yearReviewProvider(year))
                .when(
                  loading: () => const Center(
                    key: ValueKey('year-loading'),
                    child: CircularProgressIndicator(),
                  ),
                  error: (error, _) => StatusMessage.failure(
                    key: const ValueKey('year-error'),
                    title: 'Could not look back over your year',
                    error: error,
                  ),
                  data: (review) => ReadableBody(
                    key: const ValueKey('data'),
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                      children: [
                        if (years.length > 1)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final option in years)
                                  ChoiceChip(
                                    label: Text('$option'),
                                    selected: option == year,
                                    onSelected: (_) =>
                                        setState(() => _chosen = option),
                                  ),
                              ],
                            ),
                          ),
                        Arrive(
                          trigger: year,
                          child: _Review(review: review),
                        ),
                      ],
                    ),
                  ),
                );
          },
        ),
      ),
    );
  }
}

class _Review extends StatelessWidget {
  const _Review({required this.review});

  final YearReview review;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final color = review.favoriteColor;
    final value = review.bestValue;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        RinseCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${review.year}',
                style: theme.textTheme.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${counted(review.wears, 'wear')} of '
                '${counted(review.garmentsWorn, 'garment')}, over '
                '${counted(review.daysLogged, 'day')} you wrote down.',
                style: muted,
              ),
              if (review.busiestMonth case final int month)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'You wrote down the most days in ${monthNames[month - 1]}.',
                    style: muted,
                  ),
                ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () => showYearPicture(context, review),
                icon: const Icon(Icons.image_outlined),
                label: const Text('Make a picture to share'),
              ),
            ],
          ),
        ),
        if (review.topWorn.isNotEmpty)
          GroupCard(
            title: 'Most worn',
            children: [
              for (final (:item, :wears) in review.topWorn)
                _Garment(item: item, detail: counted(wears, 'time')),
            ],
          ),
        if (value != null)
          GroupCard(
            title: 'Best value',
            children: [
              _Garment(
                item: value,
                detail:
                    '${formatMoney(value.costPerWear!, value.purchase!.currencyCode)} '
                    'a wear so far',
              ),
            ],
          ),
        if (color != null)
          GroupCard(
            title: 'Favorite color',
            children: [
              ListTile(
                leading: ColorDot(
                  Color(0xFF000000 | color.family.swatch.rgb),
                  size: 40,
                ),
                title: Text(color.family.label),
                subtitle: Text(
                  '${(color.share * 100).round()}% of what you wore',
                ),
              ),
            ],
          ),
        if (review.forgotten.isNotEmpty)
          GroupCard(
            title: 'Not worn in ${review.year}',
            children: [
              for (final item in review.forgotten.take(_shown))
                _Garment(
                  item: item,
                  detail: 'Wear it, sell it or give it away',
                ),
              if (review.forgotten.length > _shown)
                ListTile(
                  title: Text(
                    'and ${review.forgotten.length - _shown} more',
                    style: muted,
                  ),
                ),
            ],
          ),
      ],
    );
  }

  static const _shown = 6;
}

String counted(int n, String noun) => n == 1 ? '1 $noun' : '$n ${noun}s';

class _Garment extends StatelessWidget {
  const _Garment({required this.item, required this.detail});

  final WardrobeItem item;
  final String detail;

  @override
  Widget build(BuildContext context) => ListTile(
    leading: ItemThumbnail(item: item, size: 48),
    title: Text(item.displayName),
    subtitle: Text(detail),
    // Something sold since has no page of its own any more.
    onTap: item.lifecycle.isOwned
        ? () => context.push('/item/${item.id.value}')
        : null,
  );
}
