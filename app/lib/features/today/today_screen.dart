/// Everything about today in one place: the weather, what to put on, and what
/// the washing is waiting for.
///
/// Nothing here is worked out here. The outfit is the week's plan or the same
/// idea the Outfits tab would give, the times are the Laundry tab's, and each
/// card opens the screen it came from.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/motion.dart';
import '../../widgets/notice.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/state_view.dart';
import '../../widgets/status_message.dart';
import '../calendar/calendar_providers.dart';
import '../calendar/calendar_words.dart';
import '../history/wear_log.dart';
import '../laundry/dry_by_card.dart';
import '../laundry/laundry_controller.dart';
import '../laundry/put_away_sheet.dart';
import '../laundry/wash_nudge_card.dart';
import '../laundry/wash_timer_card.dart';
import '../outfits/outfit_controller.dart';
import '../outfits/outfit_pieces.dart';
import '../outfits/weather_strip.dart';
import '../plan/week_plan_providers.dart';
import '../plan/week_plan_screen.dart' show warningText;
import '../../widgets/wide_layout.dart';

const _gap = SizedBox(height: 12);

class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(calendarTodayProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: ReadableAppBar(title: const Text('Today'), width: wideWidth),
      body: ContentSwitch(
        alignment: Alignment.center,
        child: ref
            .watch(ownedItemsProvider)
            .when(
              loading: () => const Center(
                key: ValueKey('loading'),
                child: CircularProgressIndicator(),
              ),
              error: (error, _) => StatusMessage.failure(
                key: const ValueKey('error'),
                title: 'Could not read your wardrobe',
                error: error,
              ),
              data: (items) => items.isEmpty
                  ? EmptyView(
                      key: const ValueKey('empty'),
                      icon: Icons.today_outlined,
                      title: 'Nothing to wear yet',
                      message:
                          'Add some clothes, and this page says what to put on '
                          'and what the washing is up to.',
                      action: FilledButton(
                        onPressed: () => context.push('/scan'),
                        child: const Text('Add a garment'),
                      ),
                    )
                  : ReadableList(
                      key: const ValueKey('data'),
                      width: wideWidth,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                      children: [
                        Text(
                          dayTitle(today, relativeTo: today),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 8),
                        const WeatherStrip(),
                        const SizedBox(height: 8),
                        CardColumns(
                          // Each card brings the space under it, because the
                          // laundry ones are often not there at all.
                          gap: 0,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: _Dress(items: items),
                            ),
                            const _Washing(),
                            const _Tomorrow(),
                          ],
                        ),
                      ],
                    ),
            ),
      ),
    );
  }
}

/// What you have on, or what to put on: the day's wears if there are any, then
/// the plan, then an idea.
class _Dress extends ConsumerWidget {
  const _Dress({required this.items});

  final List<WardrobeItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(calendarTodayProvider);
    final worn = ref.watch(wearCalendarProvider).valueOrNull?.on(today);
    if (worn != null && worn.present.isNotEmpty) return _Wearing(day: worn);
    final plan = ref.watch(weekPlanProvider)[today];
    if (plan != null) return _Planned(plan: plan, items: items);
    return const _Idea();
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
    ),
  );
}

class _Wearing extends StatelessWidget {
  const _Wearing({required this.day});

  final WearDay day;

  @override
  Widget build(BuildContext context) => RinseCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('You are wearing'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final piece in day.present)
              Tooltip(
                message: piece.item!.displayName,
                child: InkWell(
                  borderRadius: context.rinse.tileBorderRadius,
                  onTap: () => context.push('/item/${piece.itemId.value}'),
                  child: Semantics(
                    button: true,
                    label: piece.item!.displayName,
                    child: ItemThumbnail(item: piece.item!, size: 72),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: TextButton(
            onPressed: () => context.push('/laundry/worn'),
            child: const Text('Add something else'),
          ),
        ),
      ],
    ),
  );
}

class _Planned extends ConsumerWidget {
  const _Planned({required this.plan, required this.items});

  final PlannedOutfit plan;
  final List<WardrobeItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(calendarTodayProvider);
    final byId = {for (final item in items) item.id: item};
    final pieces = [for (final id in plan.itemIds) ?byId[id]];
    final warnings = [
      for (final warning in ref.watch(planWarningsProvider))
        if (warning.date == today) warning,
    ];
    final plans = ref.read(weekPlanProvider.notifier);
    final ids = [for (final item in pieces) item.id];

    return RinseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(plan.name ?? 'Planned for today'),
          if (pieces.isNotEmpty) OutfitPieces(items: pieces),
          for (final warning in warnings)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Notice(
                icon: Icons.info_outline,
                text: warningText(warning, today),
                warning: true,
              ),
            ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: () => context.push('/plan'),
                child: const Text('Change'),
              ),
              if (ids.isNotEmpty)
                FilledButton.icon(
                  onPressed: () => wearWithUndo(
                    context,
                    ids: ids,
                    action: () async {
                      final outcome = await ref
                          .read(outfitControllerProvider)
                          .wearItems(ids);
                      await plans.clear(today);
                      return outcome;
                    },
                    alsoUndo: () => plans.put(today, plan),
                  ),
                  icon: const Icon(Icons.checkroom_outlined, size: 18),
                  label: const Text("I'm wearing this"),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Idea extends ConsumerStatefulWidget {
  const _Idea();

  @override
  ConsumerState<_Idea> createState() => _IdeaState();
}

class _IdeaState extends ConsumerState<_Idea> {
  int _shown = 0;

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(calendarTodayProvider);
    final occasion = ref.watch(
      outfitRequestProvider.select((request) => request.occasion),
    );
    final ideas = ref.watch(dayIdeasProvider((today, occasion)));

    if (ideas.isEmpty) {
      return RinseCard(
        onTap: () => context.push('/laundry/worn'),
        child: const Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Heading('What did you wear today?'),
            Text(
              'There is no outfit to suggest from what is clean. Tap to say '
              'what you have on.',
            ),
          ],
        ),
      );
    }

    final idea = ideas[_shown % ideas.length];
    return RinseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'An idea for today',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          Arrive(
            trigger: _shown,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if ([...idea.weatherReasons, ...idea.reasons].firstOrNull
                    case final String why)
                  Text(
                    why,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 12),
                OutfitPieces(items: idea.items),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              if (ideas.length > 1)
                FilledButton.tonal(
                  onPressed: () => setState(() => _shown++),
                  child: const Text('Another'),
                ),
              FilledButton.icon(
                onPressed: () => wearWithUndo(
                  context,
                  ids: idea.itemIds,
                  action: () => ref
                      .read(outfitControllerProvider)
                      .wearItems(idea.itemIds, occasion: occasion.name),
                ),
                icon: const Icon(Icons.checkroom_outlined, size: 18),
                label: const Text("I'm wearing this"),
              ),
            ],
          ),
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: TextButton(
              onPressed: () => context.push('/laundry/worn'),
              child: const Text('Wearing something else'),
            ),
          ),
        ],
      ),
    );
  }
}

/// The wash that is running, what is on the line, and whether to start one.
class _Washing extends ConsumerWidget {
  const _Washing();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drying =
        ref.watch(pileProvider(LifecycleState.beingDried)).valueOrNull ??
        const <WardrobeItem>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const WashTimerCard(padding: EdgeInsets.only(bottom: 12)),
        if (drying.isNotEmpty) ...[_Drying(items: drying), _gap],
        const WashNudgeCard(padding: EdgeInsets.only(bottom: 12)),
      ],
    );
  }
}

class _Drying extends ConsumerWidget {
  const _Drying({required this.items});

  final List<WardrobeItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = ref.watch(dryByClockProvider)();
    final since = ref.watch(dryingSinceProvider).valueOrNull ?? const {};
    final doneAt = estimateDrying(
      items,
      DryingPlace.indoors,
      startedAt: (item) => (since[item.id] ?? item.updatedAt).toLocal(),
    ).doneAt;
    final dry = doneAt != null && !doneAt.isAfter(now);

    return RinseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dry_outlined, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${items.length} drying',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          if (doneAt != null) ...[
            const SizedBox(height: 6),
            Text(
              dry
                  ? 'Should be dry by now. Feel the thick bits first.'
                  : 'On a rack indoors: ${dryWhen(context, doneAt, now)}.',
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (dry)
                FilledButton(
                  onPressed: () => showPutAway(context, items),
                  child: const Text('Put away'),
                )
              else
                FilledButton.tonal(
                  onPressed: () => showPutAway(context, items),
                  child: const Text('Put away'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tomorrow's plan, or the way to make one.
class _Tomorrow extends ConsumerWidget {
  const _Tomorrow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tomorrow = ref.watch(calendarTodayProvider).next;
    final plan = ref.watch(weekPlanProvider)[tomorrow];
    final owned = ref.watch(ownedItemsProvider).valueOrNull ?? const [];
    final byId = {for (final item in owned) item.id: item};
    final pieces = [
      for (final id in plan?.itemIds ?? const <ItemId>[]) ?byId[id],
    ];
    final problems = ref
        .watch(planWarningsProvider)
        .where((warning) => warning.date == tomorrow)
        .length;

    return RinseCard(
      onTap: () => context.push('/plan'),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tomorrow',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  pieces.isEmpty
                      ? 'Nothing planned. Tap to plan the week.'
                      : [
                          plan?.name ??
                              [
                                for (final item in pieces) item.displayName,
                              ].join(', '),
                          if (problems == 1) '1 thing to sort out first',
                          if (problems > 1)
                            '$problems things to sort out first',
                        ].join('. '),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
  }
}
