/// The sync controls, on the settings screen.
///
/// What most people want from it is one line, "up to date", and one button to
/// add a device. The token that all of it rests on is under Advanced: it has to
/// be reachable, since there is no account to recover it from, but it is not
/// where anybody should have to start.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/api/ai_gateway.dart' show wakingAfter;
import '../../widgets/rinse_kit.dart' show InsetPanel;
import '../settings/setting_info.dart' show RowDivider;
import 'link_screen.dart' show linkRoute;
import 'pairing.dart';
import 'pairing_code.dart';
import 'photo_transfer.dart' show PhotoReport;
import 'sync_controller.dart';

class SyncSection extends ConsumerWidget {
  const SyncSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The demo's wardrobe is made up, and it may be on the same site as
    // somebody's real one. It has no business holding a key.
    if (!ref.watch(liveAppProvider)) {
      return const _Line(
        icon: Icons.cloud_off_outlined,
        text:
            'In the app itself, this keeps your phone and your computer on '
            'the same wardrobe. It is switched off here.',
      );
    }

    final linked = ref.watch(syncTokenProvider) != null;
    final state = ref.watch(syncControllerProvider);
    final auto = ref.watch(autoSyncOnProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 4),
        const SyncStatus(),
        const SizedBox(height: 12),
        // Stacked, like Backup's: at 320 px and large text two labelled
        // buttons do not share a row.
        if (linked) ...[
          FilledButton.icon(
            onPressed: state is SyncRunning
                ? null
                : () => unawaited(
                    ref.read(syncControllerProvider.notifier).run(),
                  ),
            icon: const Icon(Icons.sync),
            label: const Text('Sync now'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => context.push(linkRoute),
            icon: const Icon(Icons.qr_code_2),
            label: const Text('Link another device'),
          ),
          const RowDivider(),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Sync by itself'),
            subtitle: Text(
              auto
                  ? 'On — when you open the app, and after changes'
                  : 'Off — only when you tap Sync now',
            ),
            value: auto,
            onChanged: (on) async {
              await ref.read(settingsStoreProvider).setAutoSync(on);
              ref.read(autoSyncOnProvider.notifier).state = on;
            },
          ),
        ] else
          FilledButton.icon(
            onPressed: () => context.push(linkRoute),
            icon: const Icon(Icons.devices_outlined),
            label: const Text('Link a device'),
          ),
        const _Advanced(),
      ],
    );
  }
}

/// How sync is getting on, in a line.
///
/// A failure that will mend itself is said in the same quiet colour as
/// everything else. Only one that needs the person is in red.
class SyncStatus extends ConsumerStatefulWidget {
  const SyncStatus({super.key});

  @override
  ConsumerState<SyncStatus> createState() => _SyncStatusState();
}

class _SyncStatusState extends ConsumerState<SyncStatus> {
  /// Whether a sync has been running long enough to need explaining.
  ///
  /// The same idea as the settings screen's server check: a free-tier host
  /// that has gone to sleep takes the better part of a minute to answer, and
  /// "Syncing…" with nothing else for that long reads as a hang.
  bool _waking = false;
  Timer? _wakingTimer;

  @override
  void initState() {
    super.initState();
    ref.listenManual(syncControllerProvider, (_, next) {
      _wakingTimer?.cancel();
      if (next is SyncRunning) {
        _wakingTimer = Timer(wakingAfter, () {
          if (mounted) setState(() => _waking = true);
        });
      } else if (_waking) {
        setState(() => _waking = false);
      }
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _wakingTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final auto = ref.watch(autoSyncOnProvider);
    final last = ref.watch(settingsStoreProvider).syncedAt;
    final since = last == null ? '' : ' Last synced ${_ago(last)}.';

    return switch (ref.watch(syncControllerProvider)) {
      SyncOff() => const _Line(
        icon: Icons.cloud_off_outlined,
        text: 'Not linked. Your wardrobe is only on this device.',
      ),
      SyncIdle() => _Line(
        icon: Icons.cloud_queue,
        text: last == null
            ? 'Linked. Nothing has been synced yet.'
            : since.trim(),
      ),
      // Once photographs are moving the server is plainly awake, and how far it
      // has got says more than a guess at why it is slow.
      SyncRunning(:final photos?) => _Line(
        icon: Icons.sync,
        text: photos.label,
      ),
      SyncRunning() => _Line(
        icon: Icons.sync,
        text: _waking
            ? 'Still syncing. A server that sleeps when idle can take up to a '
                  'minute to wake, and this is the request that wakes it.'
            : 'Syncing…',
      ),
      // Not in the colour of success while a photograph is missing somewhere.
      SyncDone(:final report, :final photos) => _Line(
        icon: photos.problem == null
            ? Icons.cloud_done_outlined
            : Icons.info_outline,
        text: '${_summarise(report, photos)}$since',
        detail: photos.problem,
        color: photos.problem == null ? context.rinse.textAccent : null,
      ),
      // The garments did go through, so "not synced" would be untrue.
      SyncFailed(:final message, isRetryable: true, garmentsSynced: true) =>
        _Line(
          icon: Icons.cloud_off_outlined,
          text: auto
              ? 'Some photos are still to come. It will carry on by itself.'
              : 'Some photos are still to come. Sync again to carry on.',
          detail: message,
        ),
      SyncFailed(:final message, isRetryable: true) => _Line(
        icon: Icons.cloud_off_outlined,
        text: auto
            ? 'Not synced just now. It will try again by itself.$since'
            : 'That did not work. Try again in a while.$since',
        detail: message,
      ),
      SyncFailed(:final message) => _Line(
        icon: Icons.error_outline,
        text: message,
        color: scheme.error,
      ),
    };
  }
}

class _Line extends StatelessWidget {
  const _Line({
    required this.icon,
    required this.text,
    this.detail,
    this.color,
  });

  final IconData icon;
  final String text;

  /// The technical words, smaller.
  final String? detail;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ink = color ?? theme.colorScheme.onSurfaceVariant;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: ink),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                text,
                style: theme.textTheme.bodyMedium?.copyWith(color: ink),
              ),
              if (detail case final String detail)
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What a run actually did, rather than a bare tick.
///
/// Conflicts are named because they are the interesting case: two devices
/// disagreed and the app chose, and someone who has just watched a field
/// change deserves to know why rather than suspecting a bug.
String _summarise(SyncReport report, PhotoReport photos) {
  final parts = <String>[];
  if (report.pulled > 0) parts.add('${report.pulled} received');
  if (report.pushed > 0) parts.add('${report.pushed} sent');
  if (report.hadConflicts) {
    final count = report.merged.length;
    parts.add('$count reconciled by which source was more reliable');
  }
  final what = photos.summary == null && photos.problem == null
      ? 'Up to date'
      : 'Garments up to date';
  return [
    parts.isEmpty ? '$what.' : '$what: ${parts.join(', ')}.',
    ?photos.summary,
  ].join(' ');
}

String _ago(DateTime at) {
  String some(int n, String one) => '$n $one${n == 1 ? '' : 's'} ago';
  final elapsed = DateTime.now().difference(at);
  if (elapsed.inMinutes < 1) return 'just now';
  if (elapsed.inHours < 1) return some(elapsed.inMinutes, 'minute');
  if (elapsed.inDays < 1) return some(elapsed.inHours, 'hour');
  return some(elapsed.inDays, 'day');
}

/// The token itself, and leaving.
class _Advanced extends ConsumerStatefulWidget {
  const _Advanced();

  @override
  ConsumerState<_Advanced> createState() => _AdvancedState();
}

class _AdvancedState extends ConsumerState<_Advanced> {
  final _token = TextEditingController();
  bool _revealed = false;
  String? _problem;

  @override
  void dispose() {
    _token.dispose();
    super.dispose();
  }

  void _say(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _use() async {
    final text = _token.text.trim();
    // The other kind of code, in the wrong field. Kept as a token it would be a
    // new and empty account, and nothing would ever say why.
    if (PairingCode.looksLikeOne(text)) {
      _token.clear();
      ref.read(incomingCodeProvider).put(text);
      unawaited(context.push(linkRoute));
      return;
    }
    if (!isUsableToken(text)) {
      setState(
        () => _problem = 'A sync token is at least 32 letters and digits.',
      );
      return;
    }
    setState(() => _problem = null);
    await ref.read(syncControllerProvider.notifier).setToken(text);
    _token.clear();
    if (mounted) _say('Sync token saved.');
  }

  Future<void> _unlink() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Unlink this device?'),
        scrollable: true,
        content: const Text(
          'Everything stays on this device, and your other devices keep '
          'syncing. This one stops.\n\n'
          'The copy on the server stays too, and the sync token is the only '
          'key to it. If no other device is linked, copy the token first and '
          'keep it with your passwords, or that copy is out of reach for good.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _revealed = false);
    await ref.read(pairingProvider).unlink();
  }

  Future<void> _deleteFromServer() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete the copy on the server?'),
        scrollable: true,
        content: const Text(
          'Every garment, its history and its photos are deleted from the '
          'server, and this cannot be undone.\n\n'
          'Everything stays on this device and on your other devices, but they '
          'all stop syncing. To sync again, turn on sync here, then unlink each '
          'other device and link it with the new code.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete from server'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _revealed = false);
    final problem = await ref
        .read(syncControllerProvider.notifier)
        .deleteFromServer();
    if (mounted) {
      _say(
        problem == null
            ? 'Deleted from the server. This device is no longer linked.'
            : 'The server did not confirm it. $problem',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final token = ref.watch(syncTokenProvider);
    final running = ref.watch(syncControllerProvider) is SyncRunning;

    return ExpansionTile(
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      title: const Text('Sync token'),
      subtitle: Text(
        token == null ? 'For setting up by hand' : 'The key, and unlinking',
      ),
      children: [
        if (token == null) ...[
          TextField(
            controller: _token,
            obscureText: !_revealed,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              labelText: 'Sync token',
              hintText: 'Paste an existing token',
              errorText: _problem,
              errorMaxLines: 3,
              suffixIcon: IconButton(
                onPressed: () => setState(() => _revealed = !_revealed),
                icon: Icon(_revealed ? Icons.visibility_off : Icons.visibility),
                tooltip: _revealed ? 'Hide' : 'Show',
              ),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton(onPressed: _use, child: const Text('Use this token')),
        ] else ...[
          if (_revealed)
            InsetPanel(child: SelectableText(token))
          else
            OutlinedButton.icon(
              onPressed: () => setState(() => _revealed = true),
              icon: const Icon(Icons.visibility),
              label: const Text('Show the token'),
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: token));
              if (mounted) _say('Sync token copied.');
            },
            icon: const Icon(Icons.copy_outlined),
            label: const Text('Copy the token'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            // Not while one is in flight: it would finish afterwards and write
            // down how far it got with an account this device has left.
            onPressed: running ? null : _unlink,
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            icon: const Icon(Icons.link_off),
            label: const Text('Unlink this device'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: running ? null : _deleteFromServer,
            style: OutlinedButton.styleFrom(
              foregroundColor: theme.colorScheme.error,
            ),
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('Delete the copy on the server'),
          ),
        ],
        const SizedBox(height: 12),
        const _Warning(),
      ],
    );
  }
}

class _Warning extends StatelessWidget {
  const _Warning();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return InsetPanel(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.key_outlined,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              // Said before it matters, not after. This is the whole security
              // model, and it is unusual enough that assuming an account is
              // the natural mistake.
              'This token is the only key to your synced wardrobe. There is no '
              'password and no recovery: anyone who has it can read and change '
              'your wardrobe, and losing it means losing the copy on the '
              'server. Keep it somewhere you keep passwords.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The explanation behind the Sync group's info button.
const syncInfo =
    'Optional. Everything works without it — sync copies your wardrobe between '
    'your own devices through the same server that does the scanning.\n\n'
    'Link each device once. After that they keep up with each other when you '
    'open them and after you change something.';
