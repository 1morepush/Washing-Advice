/// Where the server is: the field, the check, and what the check found.
///
/// Used in three places (Settings, the first-run setup page, and linking a
/// device), because a person who has to type an address should meet the same
/// field and the same answers wherever they are asked for it.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/api/ai_gateway.dart' show wakingAfter;
import '../../data/api/http_sync_remote.dart' show tokenMayTravelTo;
import '../../widgets/rinse_kit.dart';
import '../sync/pairing.dart';
import '../sync/pairing_code.dart' show isLoopback;
import 'setting_info.dart';

/// What somebody typed, as an address the app can use, or why it is not one.
///
/// People leave off the `https://`, and are right to: it is filled in, as plain
/// `http://` only for this machine or a home network, where there is rarely a
/// certificate to be had.
({String? address, String? problem}) readServerAddress(String typed) {
  final text = typed.trim();
  if (text.isEmpty) return (address: '', problem: null);

  const wrong =
      'That does not look like a server address. It should be like '
      'https://my-server.example.com';

  Uri? parse(String text) {
    final uri = Uri.tryParse(text);
    return uri == null || uri.host.isEmpty ? null : uri;
  }

  if (text.contains('://')) {
    final uri = parse(text);
    final ok =
        uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment &&
        !text.contains(RegExp(r'\s'));
    return ok
        ? (address: text, problem: null)
        : (address: null, problem: wrong);
  }

  final guess = parse('http://$text');
  if (guess == null) return (address: null, problem: wrong);
  return readServerAddress(
    '${tokenMayTravelTo(guess) ? 'http' : 'https'}://$text',
  );
}

/// What is likely to be wrong with [server], for somebody it did not answer.
String unreachableHint(Uri server, {Uri? page}) {
  if (isLoopback(server)) {
    return '"${server.host}" means this device itself. If the server runs on '
        'another computer, use that computer\'s address.';
  }
  if (browserBlocks(server, page)) {
    return 'This app was opened over https://, and a browser will not let it '
        'talk to an http:// address. $httpsAdvice';
  }
  if (server.host.toLowerCase().endsWith('.ts.net')) {
    return 'Check that Tailscale is switched on, both on this device and on '
        'the computer with the server, and that the server is running.'
        '${page == null ? '' : ' Its CORS_ALLOWED_ORIGINS setting has to '
                  'include ${page.origin}.'}';
  }
  return page == null
      ? 'Check the address, and that the server is running.'
      : 'Check the address, and that the server is running. If it is, its '
            'CORS_ALLOWED_ORIGINS setting has to include ${page.origin}.';
}

/// The address field with its "Save and test" button and the answer below it.
class ServerAddressForm extends ConsumerStatefulWidget {
  const ServerAddressForm({this.onChecked, super.key});

  /// Told after each save, with whether the server answered.
  final ValueChanged<bool>? onChecked;

  @override
  ConsumerState<ServerAddressForm> createState() => _ServerAddressFormState();
}

class _ServerAddressFormState extends ConsumerState<ServerAddressForm> {
  late final TextEditingController _url = TextEditingController(
    // The guess at localhost is a hint and not a value: in the field it reads
    // as something that has been set up.
    text: !ref.read(liveAppProvider) || ref.read(serverConfiguredProvider)
        ? ref.read(backendUrlProvider)
        : '',
  );

  String? _problem;
  ServerHealth? _health;
  bool _checking = false;

  /// Whether the check has been running long enough to need explaining.
  ///
  /// A sleeping free-tier host takes tens of seconds to answer its first
  /// request. Silence for that long reads as a failure, and the user's next
  /// move is to change a setting that was never wrong.
  bool _waking = false;
  Timer? _wakingTimer;

  @override
  void dispose() {
    _wakingTimer?.cancel();
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final (:address, :problem) = readServerAddress(_url.text);
    setState(() {
      _problem = problem;
      _health = null;
    });
    if (address == null) return;
    if (address != _url.text) _url.text = address;
    setState(() => _checking = true);
    await saveServerAddress(ref, address);
    if (mounted) await _check();
  }

  Future<void> _check() async {
    setState(() => _waking = false);
    _wakingTimer?.cancel();
    _wakingTimer = Timer(wakingAfter, () {
      if (mounted) setState(() => _waking = true);
    });

    ServerHealth result;
    try {
      result = await ref.read(aiGatewayProvider).health();
    } on Object catch (error) {
      result = (reachable: false, status: 'unreachable', problem: '$error');
    }

    _wakingTimer?.cancel();
    if (!mounted) return;
    setState(() {
      _health = result;
      _checking = false;
      _waking = false;
    });
    widget.onChecked?.call(result.reachable);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextField(
        controller: _url,
        keyboardType: TextInputType.url,
        autocorrect: false,
        onSubmitted: (_) => _checking ? null : _save(),
        decoration: InputDecoration(
          labelText: 'Server address',
          hintText: ref.watch(liveAppProvider)
              ? 'https://my-server.example.com'
              : defaultBackendUrl,
          errorText: _problem,
          errorMaxLines: 4,
        ),
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          Flexible(
            child: FilledButton(
              onPressed: _checking ? null : _save,
              child: const Text('Save and test'),
            ),
          ),
          const SizedBox(width: 12),
          if (_checking)
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
        ],
      ),
      if (_waking) ...[const SizedBox(height: 12), const WakingNote()],
      if (_health case final health?) ...[
        const SizedBox(height: 16),
        ServerHealthPanel(
          health: health,
          server: Uri.parse(ref.watch(backendUrlProvider).trim()),
        ),
      ],
    ],
  );
}

/// Why a server is taking so long to say anything.
class WakingNote extends StatelessWidget {
  const WakingNote({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      'Still waiting. A server that sleeps when idle can take up to a '
      'minute to wake, and this is the request that wakes it.',
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// The row under Advanced, folded, with the address it holds showing.
///
/// It is set once, and the only thing most people need from it is to see that
/// it is right.
class ServerAddressRow extends ConsumerWidget {
  const ServerAddressRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unset =
        ref.watch(liveAppProvider) && !ref.watch(serverConfiguredProvider);

    return ExpansionTile(
      // The default draws a line above and below, which reads as a section
      // break in the middle of a group.
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: EdgeInsets.zero,
      childrenPadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: const TitleWithInfo(
        'Server address',
        infoTitle: 'Scan backend',
        info:
            'Where photographs are sent to be identified, and where a linked '
            "device syncs. A phone cannot reach a development machine's "
            'localhost, so this is set here rather than built in.\n\n'
            'Without one, everything about the clothes already here works. '
            'Adding clothes does not, since they are read from photographs, '
            'and neither does asking for advice.',
      ),
      // The address in force and not what is typed in the field, which may be
      // half an edit nobody has tested.
      subtitle: Text(
        unset ? 'Not set up' : ref.watch(backendUrlProvider),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: context.rinse.textAccent,
          fontWeight: FontWeight.w800,
        ),
      ),
      children: const [
        SizedBox(height: 8),
        ServerAddressForm(),
        SizedBox(height: 8),
      ],
    );
  }
}

/// What `/health` said.
///
/// Three outcomes, not two. The server answers `degraded` at 200 when it is
/// running but its vision provider is misconfigured, which is a different
/// problem from being unreachable and needs a different fix from the user.
class ServerHealthPanel extends ConsumerWidget {
  const ServerHealthPanel({
    required this.health,
    required this.server,
    super.key,
  });

  final ServerHealth health;
  final Uri server;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final isOk = health.reachable && health.status == 'ok';

    final (IconData icon, Color color, String title) = switch (health) {
      (reachable: false, status: _, problem: _) => (
        Icons.cloud_off,
        scheme.error,
        'Could not reach the server',
      ),
      (reachable: true, status: 'ok', problem: _) => (
        Icons.check_circle_outline,
        context.rinse.textAccent,
        'Connected',
      ),
      _ => (
        Icons.warning_amber_outlined,
        scheme.tertiary,
        'Reachable, but not ready to scan',
      ),
    };
    final detail = Theme.of(
      context,
    ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant);

    return Semantics(
      liveRegion: true,
      child: InsetPanel(
        padding: const EdgeInsets.all(16),
        tint: isOk ? null : scheme.errorContainer.withValues(alpha: 0.4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (!health.reachable) ...[
                    const SizedBox(height: 4),
                    Text(
                      unreachableHint(
                        server,
                        page: ref.watch(pageAddressProvider),
                      ),
                      style: detail,
                    ),
                  ],
                  // The raw words last. They are for whoever has to work out
                  // what happened, which is not usually the reader.
                  if (health.problem case final String problem) ...[
                    const SizedBox(height: 4),
                    Text(problem, style: detail),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
