/// The mending pile: every garment with something wrong a needle can fix.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/back_navigation.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/motion.dart';
import '../../widgets/notice.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/state_view.dart';
import '../../widgets/status_message.dart';
import '../history/undo.dart';
import '../laundry/laundry_controller.dart';
import '../../widgets/wide_layout.dart';

final repairsProvider = Provider<AsyncValue<List<RepairJob>>>(
  (ref) => ref.watch(ownedItemsProvider).whenData(repairsIn),
);

class RepairController {
  const RepairController(this._ref);

  final Ref _ref;

  /// Records that [type] is mended, and returns the garment to the wardrobe
  /// when that was the last thing keeping it out. The answer takes it back.
  Future<Future<void> Function()> mended(ItemId id, WearType type) async {
    final repository = _ref.read(wardrobeRepositoryProvider);
    final item = await repository.liveById(id);
    if (item == null) return () async {};

    final fixed = item.copyWith(
      condition: item.condition.mended(type),
      updatedAt: DateTime.now(),
    );
    await repository.save(fixed);
    _ref.invalidate(itemProvider(id));

    final returns =
        item.lifecycle == LifecycleState.beingRepaired &&
        repairsIn([fixed]).isEmpty;
    final laundry = _ref.read(laundryControllerProvider);
    if (returns) await laundry.move([id], LifecycleState.active);

    return () async {
      final now = await repository.liveById(id);
      if (now == null) return;
      await repository.save(
        now.copyWith(
          // Only the reports taken off go back on, so that anything recorded
          // in between is kept.
          condition: ConditionAssessment([
            ...now.condition.observations,
            for (final seen in item.condition.observations)
              if (seen.type == type) seen,
          ]),
          updatedAt: DateTime.now(),
        ),
      );
      _ref.invalidate(itemProvider(id));
      if (returns && now.lifecycle == LifecycleState.active) {
        await laundry.move([id], LifecycleState.beingRepaired);
      }
    };
  }
}

final repairControllerProvider = Provider<RepairController>(
  RepairController.new,
);

class RepairsScreen extends ConsumerWidget {
  const RepairsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Set aside, with nothing on record to say why.
    final aside =
        ref.watch(pileProvider(LifecycleState.beingRepaired)).valueOrNull ??
        const <WardrobeItem>[];

    return Scaffold(
      appBar: ReadableAppBar(
        leading: backLeading(context, '/more'),
        title: const Text('Repairs'),
        width: wideWidth,
      ),
      body: ContentSwitch(
        alignment: Alignment.center,
        child: ref
            .watch(repairsProvider)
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
              data: (jobs) {
                final listed = {for (final job in jobs) job.item.id};
                final unexplained = [
                  for (final item in aside)
                    if (!listed.contains(item.id)) item,
                ];
                if (jobs.isEmpty && unexplained.isEmpty) {
                  return const EmptyView(
                    key: ValueKey('empty'),
                    icon: Icons.handyman_outlined,
                    title: 'Nothing to mend',
                    message:
                        'When a button comes off or a seam goes, open the '
                        'garment, report the wear, and it is listed here with '
                        'how to fix it.',
                  );
                }
                return ReadableList(
                  key: const ValueKey('data'),
                  width: wideWidth,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  // Dealt, so that opening the steps of one job does not send
                  // the others to another column.
                  children: [
                    CardColumns.dealt(
                      gap: 0,
                      children: [
                        for (final job in jobs)
                          Padding(
                            key: ValueKey(
                              '${job.item.id.value}-${job.type.name}',
                            ),
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _Job(job: job),
                          ),
                        if (unexplained.isNotEmpty)
                          GroupCard(
                            title: 'Set aside to be mended',
                            children: [
                              for (final item in unexplained)
                                ListTile(
                                  leading: ItemThumbnail(item: item, size: 48),
                                  title: Text(item.displayName),
                                  onTap: () =>
                                      context.push('/item/${item.id.value}'),
                                  trailing: TextButton(
                                    onPressed: () => withUndo(
                                      context,
                                      ids: [item.id],
                                      action: () => ref
                                          .read(laundryControllerProvider)
                                          .move([
                                            item.id,
                                          ], LifecycleState.active),
                                      message: () =>
                                          '${item.displayName} is back in your '
                                          'wardrobe.',
                                    ),
                                    child: const Text('Mended'),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
      ),
    );
  }
}

class _Job extends ConsumerStatefulWidget {
  const _Job({required this.job});

  final RepairJob job;

  @override
  ConsumerState<_Job> createState() => _JobState();
}

class _JobState extends ConsumerState<_Job> {
  bool _open = false;
  bool _saving = false;

  Future<void> _mended() async {
    final messenger = ScaffoldMessenger.of(context);
    final item = widget.job.item;
    setState(() => _saving = true);
    try {
      final undo = await ref
          .read(repairControllerProvider)
          .mended(item.id, widget.job.type);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Mended: ${item.displayName}.'),
            duration: undoWindow,
            persist: false,
            action: SnackBarAction(label: 'Undo', onPressed: undo),
          ),
        );
    } on Object {
      messenger.showSnackBar(
        const SnackBar(content: Text("That couldn't be saved. Try again.")),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final job = widget.job;
    final item = job.item;
    final aside = item.lifecycle == LifecycleState.beingRepaired;

    return RinseCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: context.rinse.tileBorderRadius,
            onTap: () => context.push('/item/${item.id.value}'),
            child: Row(
              children: [
                ItemThumbnail(item: item),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        job.guide.job,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(item.displayName),
                      Text(
                        [
                          '${job.type.label}, '
                              '${job.observation.severity.label.toLowerCase()}',
                          if (aside) 'set aside',
                        ].join(' · '),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (job.observation.note case final String note
              when note.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('“${note.trim()}”'),
            ),
          if (job.guide.beforeWashing || job.suggestsTailor)
            const SizedBox(height: 12),
          if (job.guide.beforeWashing)
            NoteRow(
              icon: Icons.local_laundry_service_outlined,
              text: 'Mend it before the next wash, which would make it worse.',
              color: theme.colorScheme.onSurfaceVariant,
            ),
          if (job.suggestsTailor)
            NoteRow(
              icon: Icons.storefront_outlined,
              text:
                  'You called this severe. If you care about it, ask a tailor '
                  'first.',
              color: theme.colorScheme.onSurfaceVariant,
            ),
          SmoothExpand(
            expanded: _open,
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: InsetPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'You need: ${job.guide.needs}',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    for (final (index, step) in job.guide.steps.indexed)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text('${index + 1}. $step'),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () => setState(() => _open = !_open),
                child: Text(_open ? 'Hide steps' : 'How to fix it'),
              ),
              if (!aside)
                TextButton(
                  onPressed: () => withUndo(
                    context,
                    ids: [item.id],
                    action: () => ref.read(laundryControllerProvider).move([
                      item.id,
                    ], LifecycleState.beingRepaired),
                    message: () =>
                        '${item.displayName} is set aside until mended.',
                  ),
                  child: const Text('Set aside'),
                ),
              FilledButton(
                onPressed: _saving ? null : _mended,
                child: const Text('Mended'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
