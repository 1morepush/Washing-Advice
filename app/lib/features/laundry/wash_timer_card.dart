/// When the running wash will be done, on the Washing pile and in passing.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/settings.dart';
import '../../widgets/rinse_kit.dart';
import 'dry_by_card.dart' show dryByClockProvider;
import 'evening_nudge.dart' show nudgesProvider;
import 'laundry_controller.dart';
import 'wash_timers.dart';

/// Every wash that is running, one row each. Nothing when none is.
class WashTimerCard extends ConsumerStatefulWidget {
  const WashTimerCard({
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 12),
    super.key,
  });

  final EdgeInsets padding;

  @override
  ConsumerState<WashTimerCard> createState() => _WashTimerCardState();
}

class _WashTimerCardState extends ConsumerState<WashTimerCard> {
  Timer? _minute;

  @override
  void dispose() {
    _minute?.cancel();
    super.dispose();
  }

  Future<void> _setReminding(bool on) async {
    final messenger = ScaffoldMessenger.of(context);
    final allowed = await ref
        .read(washTimersProvider.notifier)
        .setReminding(on);
    if (!mounted) return;
    setState(() {});
    if (!allowed) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'Notifications are off for this app. Turn them on in your '
            "phone's settings.",
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final timers = ref.watch(washTimersProvider);
    _minute?.cancel();
    if (timers.isEmpty) return const SizedBox.shrink();

    final now = ref.watch(dryByClockProvider)();
    if (timers.any((timer) => !timer.isDone(now))) {
      // Only while something is running and this is on screen.
      _minute = Timer(const Duration(seconds: 20), () => setState(() {}));
    }
    final theme = Theme.of(context);
    final canRemind = ref.watch(nudgesProvider).isSupported;

    return Padding(
      padding: widget.padding,
      child: RinseCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final timer in timers) _Running(timer: timer, now: now),
            if (canRemind)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: ref.read(settingsStoreProvider).washReminder,
                onChanged: _setReminding,
                title: const Text('Tell me when it is done'),
              )
            else
              Text(
                'Keep the app open to be told when it is done. The web app '
                'cannot remind you once it is closed.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Running extends ConsumerWidget {
  const _Running({required this.timer, required this.now});

  final WashTimer timer;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final done = timer.isDone(now);
    final timers = ref.read(washTimersProvider.notifier);
    final count = timer.itemIds.length;
    // Rounded up, so that it never says none left while it is still going.
    final left = (timer.remaining(now).inSeconds / 60).ceil();

    final controls = !done
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: '5 minutes less',
                onPressed: () =>
                    timers.adjust(timer.id, -WashTimersController.step),
                icon: const Icon(Icons.remove),
              ),
              IconButton(
                tooltip: '5 minutes more',
                onPressed: () =>
                    timers.adjust(timer.id, WashTimersController.step),
                icon: const Icon(Icons.add),
              ),
            ],
          )
        : IconButton(
            tooltip: 'Dismiss',
            onPressed: () => timers.remove(timer.id),
            icon: const Icon(Icons.close),
          );

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final large = MediaQuery.textScalerOf(context).scale(1) > 1.4;
          final stacked = large && constraints.maxWidth < 340;
          final heading = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(
                  done
                      ? Icons.notifications_active_outlined
                      : Icons.timer_outlined,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      done
                          ? 'Done. Hang it up now'
                          : 'Ready about ${clockTime(context, timer.doneAt)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      [
                        if (!done) '$left min left',
                        ?timer.programme,
                        count == 1 ? '1 garment' : '$count garments',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (!stacked) controls,
            ],
          );
          if (!stacked) return heading;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [heading, controls],
          );
        },
      ),
    );
  }
}

/// Says when a wash is done, wherever in the app somebody is.
///
/// The only reminder the web app can give, since a closed page cannot wake
/// itself. Also lets go of a timer once its clothes have left the machine.
class WashWatch extends ConsumerStatefulWidget {
  const WashWatch({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<WashWatch> createState() => _WashWatchState();
}

class _WashWatchState extends ConsumerState<WashWatch> {
  Timer? _next;

  @override
  void initState() {
    super.initState();
    if (ref.read(washTimersProvider).isNotEmpty) {
      Future.microtask(() {
        if (mounted) ref.read(washTimersProvider.notifier).tidy();
      });
    }
  }

  @override
  void dispose() {
    _next?.cancel();
    super.dispose();
  }

  void _wait(List<WashTimer> timers) {
    _next?.cancel();
    final now = ref.read(dryByClockProvider)();
    final running = [
      for (final timer in timers)
        if (!timer.isDone(now)) timer,
    ]..sort((a, b) => a.doneAt.compareTo(b.doneAt));
    if (running.isEmpty) return;
    _next = Timer(running.first.remaining(now), () {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${washDone.title}. ${washDone.body}'),
          duration: const Duration(seconds: 30),
          persist: false,
          action: SnackBarAction(
            label: 'Open',
            onPressed: () => context.go(washDone.route),
          ),
        ),
      );
      _wait(ref.read(washTimersProvider));
    });
  }

  @override
  Widget build(BuildContext context) {
    final timers = ref.watch(washTimersProvider);
    _wait(timers);
    if (timers.isNotEmpty) {
      ref.listen(
        pileProvider(LifecycleState.beingWashed),
        (_, _) => ref.read(washTimersProvider.notifier).tidy(),
      );
    }
    return widget.child;
  }
}
