/// Photograph a pile, get the loads to run.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../widgets/back_navigation.dart';
import '../../widgets/state_view.dart';
import '../laundry/laundry_controller.dart';
import 'pile_controller.dart';
import 'widgets/load_card.dart';
import '../../widgets/rinse_kit.dart';
import '../history/undo.dart';
import '../../widgets/wide_layout.dart';

class PileScreen extends ConsumerWidget {
  const PileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(pileControllerProvider);
    final controller = ref.read(pileControllerProvider.notifier);

    return LeaveScope(
      onLeave: controller.reset,
      child: Scaffold(
        appBar: ReadableAppBar(
          width: wideWidth,
          leading: backLeading(context, '/laundry', onLeave: controller.reset),
          title: const AppBarTitle('Sort the laundry'),
        ),
        body: switch (state) {
          PileIdle() => _Capture(controller: controller),
          PileAnalysing() => const LoadingView(
            title: 'Finding the clothes…',
            heading: true,
            gap: 24,
          ),
          PilePlanned() => _Plan(state: state, controller: controller),
          PileFailed(:final message, :final isRetryable) => FailureView(
            message: message,
            actionLabel: isRetryable ? 'Try again' : 'Take another photo',
            onAction: controller.reset,
          ),
        },
      ),
    );
  }
}

class _Capture extends ConsumerWidget {
  const _Capture({required this.controller});

  final PileController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final washer = ref.watch(washerProvider);

    return IntroView(
      icon: Icons.local_laundry_service_outlined,
      title: 'Photograph the pile',
      message:
          'Spread it out so each item is visible. Anything the app already '
          'knows will be recognized, and its care label used instead of a '
          'guess from a crumpled sleeve.',
      actions: [
        FilledButton.icon(
          onPressed: controller.captureAndPlan,
          icon: const Icon(Icons.camera_alt_outlined),
          label: const Text('Take a photo'),
        ),
        if (washer == null) ...[
          const SizedBox(height: 24),
          // Not a blocker. The plan is still useful without a machine — it
          // just states requirements rather than naming a programme — and
          // putting a settings screen between someone and their first
          // answer is how an app gets deleted.
          TextButton(
            onPressed: () => context.push('/settings'),
            child: const Text('Set your machine to get exact programs'),
          ),
        ],
      ],
    );
  }
}

class _Plan extends ConsumerWidget {
  const _Plan({required this.state, required this.controller});

  final PilePlanned state;
  final PileController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final plan = state.plan;

    return ReadableList(
      width: wideWidth,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        Text(switch (plan.loadCount) {
          0 => 'Nothing can be sorted yet',
          1 => 'One load',
          _ => '${plan.loadCount} loads',
        }, style: theme.textTheme.headlineMedium),
        const SizedBox(height: 4),
        Text(
          _summary(state),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),

        // Questions before answers. A detection the wardrobe half-recognised
        // is planned as a guess until somebody says which garment it is, and
        // the sorter will not place a guess — so the difference between
        // asking and not asking is a garment in a load or in "left out".
        for (final detection in state.detections)
          if (detection.needsConfirmation &&
              detection.lookalikes.isNotEmpty) ...[
            const SizedBox(height: 12),
            CappedWidth(
              child: _Confirm(detection: detection, controller: controller),
            ),
          ],

        if (state.obscuredCount > 0) ...[
          const SizedBox(height: 12),
          CappedWidth(
            child: _Notice(
              icon: Icons.layers_outlined,
              // Said plainly. Planning for what was visible and staying quiet
              // about the rest sends someone to the machine with a load that is
              // missing items they meant to wash.
              text: state.obscuredCount == 1
                  ? 'One more garment was visible but too buried to identify. '
                        'Reshuffle the pile and scan again to include it.'
                  : '${state.obscuredCount} more garments were visible but too '
                        'buried to identify. Reshuffle the pile and scan again '
                        'to include them.',
            ),
          ),
        ],

        if (ref.watch(washerProvider) == null) ...[
          const SizedBox(height: 12),
          CappedWidth(
            child: _Notice(
              icon: Icons.settings_outlined,
              text:
                  'No machine is set, so these say what each load needs rather '
                  'than which program to select.',
              onTap: () => context.push('/settings'),
            ),
          ),
        ],

        if (plan.loads.isEmpty && plan.actionable.isNotEmpty) ...[
          const SizedBox(height: 16),
          CappedWidth(child: _NothingSortable(count: plan.actionable.length)),
        ],

        const SizedBox(height: 20),
        if (plan.loads.isNotEmpty) ...[
          CardColumns(
            children: [for (final load in plan.loads) LoadCard(load: load)],
          ),
          const SizedBox(height: 12),
        ],

        if (plan.unassigned.isNotEmpty) ...[
          const SizedBox(height: 12),
          CappedWidth(child: _Unassigned(items: plan.unassigned)),
        ],

        const SizedBox(height: 24),
        // The scan is otherwise a one-off: photograph a heap, read the plan,
        // and the app forgets it ever happened. Sending the garments it
        // *recognized* to the basket makes the photograph an input to the
        // laundry screen rather than a dead end, and means the plan is still
        // there tomorrow when the machine is free.
        //
        // Recognized only. A detection the wardrobe could not place is a draft
        // built from the reading alone with no row behind it, and moving one
        // would mean inventing an item nobody agreed to add.
        if (_recognized(state).isNotEmpty) _AddToWash(ids: _recognized(state)),

        const SizedBox(height: 12),
        ButtonGroup(
          children: [
            FilledButton.tonal(
              onPressed: controller.reset,
              child: const Text('Scan another pile'),
            ),
          ],
        ),
      ],
    );
  }

  /// The ids of detections the wardrobe actually recognized.
  List<ItemId> _recognized(PilePlanned state) => [
    for (final detection in state.detections)
      if (detection.isRecognized) detection.item.id,
  ];

  String _summary(PilePlanned state) {
    final parts = <String>[
      '${state.detections.length} items found',
      if (state.recognizedCount > 0)
        '${state.recognizedCount} recognized from your wardrobe',
      if (state.toConfirmCount > 0) '${state.toConfirmCount} to confirm',
      if (state.unrecognizedCount - state.toConfirmCount > 0)
        '${state.unrecognizedCount - state.toConfirmCount} new',
    ];
    return parts.join(' · ');
  }
}

/// "Is this your navy Nike hoodie?" — the ambiguous middle, put to the user.
///
/// The resolver refuses to adopt a garment on a maybe, which is right: acting
/// on one is how a care label ends up applied to a different garment. But a
/// maybe left unasked is planned as a *guess*, and the sorter will not place a
/// guess — so the garment lands in "left out" when its real label was in the
/// wardrobe all along. One tap settles it either way.
class _Confirm extends StatelessWidget {
  const _Confirm({required this.detection, required this.controller});

  final PileDetection detection;
  final PileController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final best = detection.lookalikes.first;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Is this your ${best.displayName}?',
              style: theme.textTheme.titleSmall,
            ),
            if (detection.confirmReason case final String reason) ...[
              const SizedBox(height: 4),
              Text(
                reason,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final match in detection.lookalikes)
                  FilledButton.tonal(
                    onPressed: () => controller.confirm(detection, match.id),
                    child: Text(match.displayName),
                  ),
                TextButton(
                  onPressed: () => controller.reject(detection),
                  child: const Text('None of these'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Items the sorter deliberately left out, each with its reason.
///
/// Shown rather than dropped. An item silently missing from the plan is one
/// the user will find still dirty later, and the reasons are actionable —
/// usually "scan its care label".
class _Unassigned extends StatelessWidget {
  const _Unassigned({required this.items});

  final List<UnassignedItem> items;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Left out', style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            for (final entry in items)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${entry.item.displayName} — ${entry.reason}',
                  style: theme.textTheme.bodyMedium,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Why a pile of clothes produced no loads.
///
/// The sorter refuses to place an item whose care it is only guessing at, and
/// a garment seen once in a heap is exactly that. That refusal is the whole
/// point of the system — sorting anyway would put a hot cotton cycle under
/// something that might be wool — but presented as an empty screen it reads as
/// the app being broken.
///
/// So it is stated as what it is: a thing the app does not know yet, with the
/// specific action that fixes it.
class _NothingSortable extends StatelessWidget {
  const _NothingSortable({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              count == 1
                  ? 'One garment needs identifying first'
                  : 'These $count garments need identifying first',
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'A garment seen once in a heap is a guess, and the app will not '
              'put a load together on a guess — that is how a jumper gets '
              'shrunk. Add each one properly, or scan its care label, and it '
              'will be recognized in every pile after that.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: FilledButton.tonalIcon(
                onPressed: () => context.push('/scan'),
                icon: const Icon(Icons.add_a_photo_outlined),
                label: const Text('Add a garment'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, this.onTap});

  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: context.rinse.tileBorderRadius,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: scheme.tertiaryContainer,
          borderRadius: context.rinse.tileBorderRadius,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 20, color: scheme.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                text,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: scheme.onTertiaryContainer,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Sends what the photograph recognized to the basket.
///
/// Its own widget because it has to remember having been pressed: the move is
/// idempotent, but a button that stays live invites a second tap and gives no
/// sign the first one did anything.
class _AddToWash extends ConsumerStatefulWidget {
  const _AddToWash({required this.ids});

  final List<ItemId> ids;

  @override
  ConsumerState<_AddToWash> createState() => _AddToWashState();
}

class _AddToWashState extends ConsumerState<_AddToWash> {
  bool _added = false;

  @override
  Widget build(BuildContext context) {
    final count = widget.ids.length;

    if (_added) {
      return Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => context.go('/laundry'),
          icon: const Icon(Icons.check),
          label: Text(
            '$count ${count == 1 ? 'item is' : 'items are'} in the wash — '
            'open Laundry',
          ),
        ),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: FilledButton.tonalIcon(
        onPressed: () async {
          final laundry = ref.read(laundryControllerProvider);
          await withUndo(
            context,
            ids: widget.ids,
            action: () => laundry.move(widget.ids, LifecycleState.inLaundry),
            alsoUndo: () async {
              if (mounted) setState(() => _added = false);
            },
            message: () => count == 1
                ? '1 garment put in the basket.'
                : '$count garments put in the basket.',
          );
          if (mounted) setState(() => _added = true);
        },
        icon: const Icon(Icons.local_laundry_service_outlined),
        label: Text('Add ${count == 1 ? 'it' : 'these $count'} to the wash'),
      ),
    );
  }
}
