/// Linking a second device: showing a code on the first, using it on the other.
///
/// One screen for both ends, because the person is holding both and should not
/// have to work out which of two screens each one needs. What it shows follows
/// from what this device is: linked already, it has a code to give; not linked,
/// it asks for one; and with a code in hand, it says what the code would do and
/// waits to be told.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/api/ai_gateway.dart' show wakingAfter;
import '../../widgets/back_navigation.dart';
import '../../widgets/rinse_kit.dart';
import '../onboarding/server_nudge.dart' show serverMissingProvider;
import '../onboarding/setup_page.dart';
import '../settings/server_address.dart';
import 'address_bar.dart';
import 'pairing.dart';
import 'pairing_code.dart';
import 'qr_view.dart';
import 'sync_controller.dart';
import 'sync_section.dart' show SyncStatus;

const linkRoute = '/link';

/// Whether this is a phone's browser tab beside a possible installed app.
/// Overridden in tests.
final phoneBrowserTabProvider = Provider<bool>((ref) => isPhoneBrowserTab);

class LinkScreen extends ConsumerStatefulWidget {
  const LinkScreen({super.key});

  @override
  ConsumerState<LinkScreen> createState() => _LinkScreenState();
}

class _LinkScreenState extends ConsumerState<LinkScreen> {
  late final IncomingCode _incoming = ref.read(incomingCodeProvider);

  /// The code being asked about.
  PairingCode? _code;

  /// Why the last one could not be used.
  String? _problem;

  /// Set once a code from this screen has been used.
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _incoming.addListener(_onIncoming);
    final text = _incoming.take();
    if (text != null) _read(text);
  }

  @override
  void dispose() {
    _incoming.removeListener(_onIncoming);
    super.dispose();
  }

  void _onIncoming() {
    final text = _incoming.take();
    if (text != null) setState(() => _read(text));
  }

  void _read(String text) {
    _done = false;
    try {
      _code = PairingCode.parse(text);
      _problem = null;
    } on PairingCodeException catch (error) {
      _code = null;
      _problem = error.message;
    }
  }

  /// Just linked, by either road: whoever has done that has been welcomed, and
  /// wants to see it work.
  Future<void> _linked() async {
    await ref.read(settingsStoreProvider).setWelcomed();
    if (mounted) {
      unawaited(ref.read(syncControllerProvider.notifier).run());
    }
  }

  Future<void> _used() async {
    await _linked();
    if (!mounted) return;
    setState(() {
      _code = null;
      _done = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final linked = ref.watch(syncTokenProvider) != null;

    return Scaffold(
      appBar: AppBar(
        leading: backLeading(context, '/settings'),
        title: const Text('Link a device'),
      ),
      body: SetupPage(
        children: [
          if (_code case final code?)
            _Confirm(
              key: ObjectKey(code),
              code: code,
              onUsed: _used,
              onCancel: () => setState(() => _code = null),
            )
          else if (_done)
            const _Linked()
          else if (linked) ...[
            if (_problem case final problem?) _Problem(problem),
            _Share(onProblem: (text) => setState(() => _problem = text)),
          ] else ...[
            _Enter(
              problem: _problem,
              onEntered: (text) => setState(() => _read(text)),
            ),
            const SizedBox(height: 28),
            _BeFirst(onStarted: _linked),
          ],
        ],
      ),
    );
  }
}

/// Asks for the code from the other device.
class _Enter extends StatefulWidget {
  const _Enter({required this.problem, required this.onEntered});

  final String? problem;
  final ValueChanged<String> onEntered;

  @override
  State<_Enter> createState() => _EnterState();
}

class _EnterState extends State<_Enter> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on Object {
      // A browser may say no. The field still takes a paste of its own.
      return;
    }
    if (!mounted || text == null || text.trim().isEmpty) return;
    _text.text = text;
    widget.onEntered(text);
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Heading('Join a wardrobe you already have'),
      const _Words(
        'On your other device, open Settings, then Sync, then "Link another '
        'device". Scan the square with this device\'s camera, or copy the '
        'code there and paste it here.',
      ),
      const SizedBox(height: 16),
      TextField(
        controller: _text,
        autocorrect: false,
        enableSuggestions: false,
        minLines: 1,
        maxLines: 4,
        onSubmitted: widget.onEntered,
        decoration: InputDecoration(
          labelText: 'Code from the other device',
          hintText: 'WA1-…',
          errorText: widget.problem,
          errorMaxLines: 6,
        ),
      ),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _paste,
        icon: const Icon(Icons.content_paste),
        label: const Text('Paste the code'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        onPressed: () => widget.onEntered(_text.text),
        child: const Text('Continue'),
      ),
    ],
  );
}

/// Makes this device the first one, for somebody with no code to enter.
class _BeFirst extends ConsumerStatefulWidget {
  const _BeFirst({required this.onStarted});

  final Future<void> Function() onStarted;

  @override
  ConsumerState<_BeFirst> createState() => _BeFirstState();
}

class _BeFirstState extends ConsumerState<_BeFirst> {
  bool _busy = false;
  String? _problem;

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    // Held on to: making the key turns the screen over to showing the code, and
    // takes this half of it away before there is a chance to say so.
    final started = widget.onStarted;
    final server = ref.read(syncBaseUrlProvider);
    final health = await ref.read(serverCheckProvider)(server);
    if (!mounted) return;
    String? problem;
    if (health.reachable) {
      try {
        await ref.read(pairingProvider).startFresh();
      } on PairingCodeException catch (error) {
        problem = error.message;
      } on StateError catch (error) {
        // No secure source of random numbers, so no key worth having.
        problem = error.message;
      }
    } else {
      problem =
          'Could not reach the server. '
          '${unreachableHint(server, page: kIsWeb ? Uri.base : null)}';
    }
    if (problem == null) return started();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const _Heading('Or start from this device'),
      const _Words(
        'Keeps a copy of this wardrobe on your server, and gives you a code '
        'for your other devices.',
      ),
      const SizedBox(height: 16),
      if (ref.watch(serverMissingProvider)) ...[
        const _Words('First, where is the server?'),
        const SizedBox(height: 12),
        const ServerAddressForm(),
      ] else ...[
        _Server(ref.watch(syncBaseUrlProvider)),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _busy ? null : _start,
          child: Text(_busy ? 'Checking the server…' : 'Turn on sync'),
        ),
        if (_busy) const _SlowNote(),
      ],
      if (_problem case final problem?) ...[
        const SizedBox(height: 12),
        _Problem(problem),
      ],
    ],
  );
}

/// Says what a code would do, and waits to be told.
class _Confirm extends ConsumerStatefulWidget {
  const _Confirm({
    required this.code,
    required this.onUsed,
    required this.onCancel,
    super.key,
  });

  final PairingCode code;
  final Future<void> Function() onUsed;
  final VoidCallback onCancel;

  @override
  ConsumerState<_Confirm> createState() => _ConfirmState();
}

class _ConfirmState extends ConsumerState<_Confirm> {
  bool _mine = false;
  bool _busy = false;

  /// Agreed to and being saved. The device is linked a moment before this
  /// screen is told, and would otherwise flash up that it already was.
  bool _applying = false;
  ServerHealth? _health;

  Future<void> _use({bool anyway = false}) async {
    if (!anyway) {
      setState(() {
        _busy = true;
        _health = null;
      });
      final health = await ref.read(serverCheckProvider)(widget.code.server);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _health = health;
      });
      if (!health.reachable) return;
    }
    setState(() => _applying = true);
    final used = await ref.read(pairingProvider).apply(widget.code);
    if (used) {
      await widget.onUsed();
    } else if (mounted) {
      setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_applying) return const Center(child: CircularProgressIndicator());

    // Watched so that the answer follows the device, not the moment of asking.
    final linked = ref.watch(syncTokenProvider) != null;
    final effect = ref.read(pairingProvider).effectOf(widget.code);

    if (effect == PairingEffect.refused) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Heading('This device is already linked'),
          const _Words(
            'The code is for a different wardrobe, so nothing has been '
            'changed. If you were sent it and were not expecting it, ignore '
            'it.\n\n'
            'If you do want to move this device, unlink it first: Settings, '
            'then Sync, then Sync token.',
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: widget.onCancel,
            child: const Text('Keep things as they are'),
          ),
        ],
      );
    }
    if (effect == PairingEffect.nothing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Heading('Already linked'),
          const _Words('This device and that one already share a wardrobe.'),
          const SizedBox(height: 20),
          FilledButton(onPressed: widget.onCancel, child: const Text('OK')),
        ],
      );
    }

    final garments = ref.watch(ownedCountProvider).valueOrNull ?? 0;
    final movesServer =
        !ref.watch(serverMissingProvider) &&
        !sameServer(ref.watch(syncBaseUrlProvider), widget.code.server);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(linked ? 'Move to this server?' : 'Link this device?'),
        _Server(widget.code.server),
        const SizedBox(height: 16),
        if (ref.watch(phoneBrowserTabProvider)) ...[
          _BrowserTabNote(code: widget.code),
          const SizedBox(height: 16),
        ],
        _Words(
          [
            if (!linked && garments > 0)
              'The $garments ${garments == 1 ? 'garment' : 'garments'} here '
                  'will be sent there and joined with the wardrobe it holds. '
                  'Joining cannot be undone.'
            else if (!linked)
              'The wardrobe it holds will be copied here, and clothes you add '
                  'here will be sent there.'
            else
              'This device will sync with it from now on.',
            'Photographs you take will be sent there to be read.',
            if (movesServer)
              'It replaces the server this device uses now, '
                  '${ref.watch(backendUrlProvider)}.',
          ].join(' '),
        ),
        const SizedBox(height: 12),
        InsetPanel(
          child: Text(
            'Anyone who has this code can see and change that wardrobe, and '
            'everything you add to it. Only go on if you made the code on '
            'another device of yours.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('The code is from my own device'),
          value: _mine,
          onChanged: _busy
              ? null
              : (value) => setState(() => _mine = value ?? false),
        ),
        const SizedBox(height: 8),
        if (_health case final health? when !health.reachable) ...[
          ServerHealthPanel(health: health, server: widget.code.server),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: _mine && !_busy ? _use : null,
          child: Text(
            _busy
                ? 'Checking the server…'
                : _health == null
                ? 'Link this device'
                : 'Try again',
          ),
        ),
        if (_busy) const _SlowNote(),
        if (_health != null && !_busy) ...[
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: _mine ? () => _use(anyway: true) : null,
            child: const Text('Link anyway, sync later'),
          ),
        ],
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : widget.onCancel,
          child: const Text('Cancel'),
        ),
      ],
    );
  }
}

/// For a phone's browser tab: the app on the Home Screen is a different place.
///
/// On an iPhone the two share no storage, and the camera always opens the tab.
/// Somebody who scans, links and then opens the icon finds an unlinked app.
class _BrowserTabNote extends StatefulWidget {
  const _BrowserTabNote({required this.code});

  final PairingCode code;

  @override
  State<_BrowserTabNote> createState() => _BrowserTabNoteState();
}

class _BrowserTabNoteState extends State<_BrowserTabNote> {
  bool _copied = false;

  @override
  Widget build(BuildContext context) => InsetPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Do you open Washing Advice from your Home Screen? That app keeps '
          'its own wardrobe, apart from this browser. Copy the code, open the '
          'app there, and paste it under Settings, Sync, Link a device.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: widget.code.encode()));
            if (mounted) setState(() => _copied = true);
          },
          icon: Icon(_copied ? Icons.check : Icons.copy_outlined),
          label: Text(_copied ? 'Copied' : 'Copy the code'),
        ),
      ],
    ),
  );
}

/// This device's code, for the next one.
class _Share extends ConsumerStatefulWidget {
  const _Share({required this.onProblem});

  final ValueChanged<String?> onProblem;

  @override
  ConsumerState<_Share> createState() => _ShareState();
}

class _ShareState extends ConsumerState<_Share> {
  bool _shown = false;
  bool _copied = false;

  @override
  Widget build(BuildContext context) {
    final backend = ref.watch(backendUrlProvider);
    ref.watch(syncTokenProvider);

    final PairingCode? code;
    try {
      code = ref.read(pairingProvider).ownCode();
    } on PairingCodeException catch (error) {
      return _Problem(error.message);
    } on FormatException {
      return _Problem('"$backend" is not a server address the app can use.');
    }
    if (code == null) return const SizedBox.shrink();

    final app = ref.watch(webAppAddressProvider);
    final warning = isLoopback(code.server)
        ? 'Your server address is ${code.server}, which means this device '
              'itself. Another one will not find it there. Give the server an '
              'address both can reach, in Settings under Advanced, and then '
              'come back.'
        : code.server.scheme == 'http' && app.scheme == 'https'
        ? 'Your server address starts with http://. The web app cannot use '
              'one of those, so this code is only good for the desktop or '
              'phone app on your home network.'
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Link another device'),
        const _Words(
          'Scan the square with the other device\'s camera. Or copy the code, '
          'send it to yourself, and paste it there under Settings, Sync, Link '
          'a device.',
        ),
        const SizedBox(height: 12),
        _Server(code.server),
        const SizedBox(height: 12),
        if (warning != null) ...[_Problem(warning), const SizedBox(height: 12)],
        InsetPanel(
          child: Text(
            'The code is the key to your wardrobe. Show it only to your own '
            'devices, and delete the message once you have used it.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
        const SizedBox(height: 16),
        // Asked for, so that opening the screen on a train does not hold up
        // the key for the carriage.
        if (_shown) ...[
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 320),
              child: ClipRRect(
                borderRadius: context.rinse.tileBorderRadius,
                child: QrView(
                  data: code.linkFor(app),
                  label: 'QR code for linking another device',
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => setState(() => _shown = false),
            child: const Text('Hide the code'),
          ),
        ] else
          FilledButton.icon(
            onPressed: () => setState(() => _shown = true),
            icon: const Icon(Icons.qr_code_2),
            label: const Text('Show the code'),
          ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            try {
              await Clipboard.setData(ClipboardData(text: code!.encode()));
              if (mounted) setState(() => _copied = true);
            } on Object {
              widget.onProblem(
                'The code could not be copied. Scan the square instead.',
              );
            }
          },
          icon: Icon(_copied ? Icons.check : Icons.copy_outlined),
          label: Text(_copied ? 'Copied' : 'Copy the code'),
        ),
      ],
    );
  }
}

class _Linked extends ConsumerWidget {
  const _Linked();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SizedBox(height: 16),
      const Center(child: IconBadge(Icons.devices_outlined, size: 96)),
      const SizedBox(height: 20),
      const Center(child: _Heading('This device is linked')),
      const SyncStatus(),
      const SizedBox(height: 24),
      FilledButton(
        onPressed: () => context.go('/'),
        child: const Text('Open my wardrobe'),
      ),
      const SizedBox(height: 8),
      OutlinedButton(
        // The screen as it is for a linked device, which is the code to share.
        onPressed: () => context.pushReplacement(linkRoute),
        child: const Text('Link another device'),
      ),
    ],
  );
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    ),
  );
}

class _Words extends StatelessWidget {
  const _Words(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }
}

/// A server, named in full. All of the address and not only its name: the part
/// a stranger would change could be any of it.
class _Server extends StatelessWidget {
  const _Server(this.server);

  final Uri server;

  @override
  Widget build(BuildContext context) {
    final text = '$server'.replaceFirst(RegExp(r'/$'), '');
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.dns_outlined, size: 20, color: context.rinse.textAccent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Semantics(
      liveRegion: true,
      child: InsetPanel(
        tint: Theme.of(
          context,
        ).colorScheme.errorContainer.withValues(alpha: 0.4),
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
      ),
    ),
  );
}

/// [WakingNote], once the wait is long enough to need it.
class _SlowNote extends StatefulWidget {
  const _SlowNote();

  @override
  State<_SlowNote> createState() => _SlowNoteState();
}

class _SlowNoteState extends State<_SlowNote> {
  bool _slow = false;
  late final Timer _timer = Timer(wakingAfter, () {
    if (mounted) setState(() => _slow = true);
  });

  @override
  void initState() {
    super.initState();
    _timer;
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => _slow
      ? const Padding(padding: EdgeInsets.only(top: 12), child: WakingNote())
      : const SizedBox.shrink();
}
