/// Linking a second device: showing a code on the first, using it on the other.
///
/// One screen for both ends, because the person is holding both and should not
/// have to work out which of two screens each one needs. What it shows follows
/// from what this device is: linked already, it has a code to give; not linked,
/// it asks for one; and with a code in hand, it says what the code would do and
/// waits to be told.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart' show WardrobeQuery;

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../data/api/ai_gateway.dart' show wakingAfter;
import '../../widgets/back_navigation.dart';
import '../../widgets/rinse_kit.dart';
import '../backup/backup_controller.dart';
import '../backup/backup_section.dart' show BackupActivityView;
import '../onboarding/server_nudge.dart' show serverMissingProvider;
import '../onboarding/setup_page.dart';
import '../settings/server_address.dart';
import 'address_bar.dart';
import 'pairing.dart';
import 'pairing_code.dart';
import 'qr_view.dart';
import 'scan_camera.dart';
import 'sync_controller.dart';
import 'sync_section.dart' show SyncStatus;

const linkRoute = '/link';

/// Wide enough for the code and the instructions side by side.
const _wideShare = 880.0;

/// Whether this is a phone's browser tab beside a possible installed app.
/// Overridden in tests.
final phoneBrowserTabProvider = Provider<bool>((ref) => isPhoneBrowserTab);

/// Whether this is a computer, in an app or a browser. A computer is the one
/// that shows the code: the phone is the one with the camera and the clothes.
bool get isComputer => switch (defaultTargetPlatform) {
  TargetPlatform.windows ||
  TargetPlatform.macOS ||
  TargetPlatform.linux => true,
  _ => false,
};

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

  /// Set when sync was turned on from here, which was done to get the code.
  bool _started = false;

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

  Future<void> _startedHere() async {
    if (mounted) setState(() => _started = true);
    await _linked();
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
    // The code beside what to do with it, where there is room for both.
    final sharing = linked && _code == null && !_done;
    final width = sharing && MediaQuery.sizeOf(context).width >= _wideShare
        ? _wideShare
        : setupPageWidth;

    return Scaffold(
      appBar: ReadableAppBar(
        width: width,
        leading: backLeading(context, '/settings'),
        title: const Text('Link a device'),
      ),
      body: SetupPage(
        width: width,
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
            _Share(
              shown: _started,
              onProblem: (text) => setState(() => _problem = text),
            ),
          ] else ...[
            if (isComputer) ...[
              _BeFirst(onStarted: _startedHere),
              const SizedBox(height: 28),
            ],
            _Enter(
              problem: _problem,
              onEntered: (text) => setState(() => _read(text)),
              onTyped: (code) => setState(() {
                _code = code;
                _problem = null;
              }),
            ),
            if (!isComputer) ...[
              const SizedBox(height: 28),
              _BeFirst(onStarted: _startedHere),
            ],
          ],
        ],
      ),
    );
  }
}

/// Asks for the code from the other device.
class _Enter extends ConsumerStatefulWidget {
  const _Enter({
    required this.problem,
    required this.onEntered,
    required this.onTyped,
  });

  final String? problem;
  final ValueChanged<String> onEntered;
  final ValueChanged<PairingCode> onTyped;

  @override
  ConsumerState<_Enter> createState() => _EnterState();
}

class _EnterState extends ConsumerState<_Enter> {
  final _text = TextEditingController();

  /// The button found nothing to paste, or was not allowed to look.
  bool _nothingPasted = false;

  bool _scanning = false;

  /// Why the camera is of no use, or what it is looking at instead.
  String? _scanProblem;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _scanned(String text) {
    // The camera may have one more look before it is put away.
    if (!mounted || !_scanning) return;
    if (PairingCode.looksLikeOne(text)) {
      setState(() => _scanning = false);
      widget.onEntered(text);
      return;
    }
    // Some other square: on a parcel, or a washing machine. Keep looking.
    const other =
        'That is not a Washing Advice code. Point the camera at the square on '
        'your other device.';
    if (_scanProblem != other) setState(() => _scanProblem = other);
  }

  List<Widget> _scanner(ScanCamera camera) => [
    if (_scanProblem case final problem?) _Problem(problem),
    if (_scanning) ...[
      Center(
        // Kept as it is when a message appears above it.
        key: const ValueKey('camera'),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: ClipRRect(
            borderRadius: context.rinse.tileBorderRadius,
            child: AspectRatio(
              aspectRatio: 1,
              child: Semantics(
                label: 'Camera, looking for the code',
                child: camera(
                  onText: _scanned,
                  onProblem: (problem) => setState(() {
                    _scanning = false;
                    _scanProblem = problem;
                  }),
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 8),
      const _Words('Move closer until the square fills most of the picture.'),
      const SizedBox(height: 12),
      OutlinedButton(
        onPressed: () => setState(() {
          _scanning = false;
          _scanProblem = null;
        }),
        child: const Text('Stop scanning'),
      ),
    ] else
      FilledButton.icon(
        onPressed: () => setState(() {
          _scanning = true;
          _scanProblem = null;
        }),
        icon: const Icon(Icons.qr_code_scanner),
        label: const Text('Scan the code'),
      ),
    const SizedBox(height: 16),
  ];

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on Object {
      // A browser may say no. The field still takes a paste of its own.
    }
    if (!mounted) return;
    final found = text != null && text.trim().isNotEmpty;
    setState(() => _nothingPasted = !found);
    if (!found) return;
    _text.text = text;
    widget.onEntered(text);
  }

  @override
  Widget build(BuildContext context) {
    final camera = ref.watch(scanCameraProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Join a wardrobe you already have'),
        _Words(
          'On your other device, open Settings, then Sync, then "Link a device", '
          'and turn on sync if it is off. '
          '${camera == null ? 'Copy the code there and paste it here.' : 'Press "Show the code" there and scan it from here, or copy the code and paste it.'}',
        ),
        const SizedBox(height: 16),
        if (camera != null) ..._scanner(camera),
        TextField(
          controller: _text,
          autocorrect: false,
          enableSuggestions: false,
          minLines: 1,
          maxLines: 4,
          // Said outright: a box of several lines otherwise takes Enter to mean
          // another line, and at a keyboard Enter is how this is sent.
          keyboardType: TextInputType.text,
          textInputAction: TextInputAction.done,
          onSubmitted: widget.onEntered,
          decoration: InputDecoration(
            labelText: 'Code from the other device',
            hintText: 'WA1-…',
            errorText: _nothingPasted
                ? 'There was nothing to paste. If you have copied the code, '
                      'press and hold in this box and choose Paste.'
                : widget.problem,
            errorMaxLines: 6,
          ),
        ),
        const SizedBox(height: 12),
        if (camera == null)
          FilledButton.icon(
            onPressed: _paste,
            icon: const Icon(Icons.content_paste),
            label: const Text('Paste the code'),
          )
        else
          FilledButton.tonalIcon(
            onPressed: _paste,
            icon: const Icon(Icons.content_paste),
            label: const Text('Paste the code'),
          ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () {
            setState(() => _nothingPasted = false);
            widget.onEntered(_text.text);
          },
          child: const Text('Continue'),
        ),
        _TypeIt(onTyped: widget.onTyped),
      ],
    );
  }
}

/// For two devices that can neither see nor message each other: the address
/// and the key, read off one screen and typed into the other.
class _TypeIt extends StatefulWidget {
  const _TypeIt({required this.onTyped});

  final ValueChanged<PairingCode> onTyped;

  @override
  State<_TypeIt> createState() => _TypeItState();
}

class _TypeItState extends State<_TypeIt> {
  final _server = TextEditingController();
  final _key = TextEditingController();
  String? _serverProblem;
  String? _keyProblem;

  @override
  void dispose() {
    _server.dispose();
    _key.dispose();
    super.dispose();
  }

  void _use() {
    final (:address, :problem) = readServerAddress(_server.text);
    setState(() {
      _serverProblem = address == ''
          ? 'Type the server address shown on the other device.'
          : problem;
      _keyProblem = null;
    });
    if (_serverProblem != null) return;
    try {
      widget.onTyped(
        PairingCode.typed(server: Uri.parse(address!), key: _key.text),
      );
    } on PairingCodeException catch (error) {
      setState(() => _keyProblem = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => ExpansionTile(
    shape: const Border(),
    collapsedShape: const Border(),
    tilePadding: EdgeInsets.zero,
    childrenPadding: const EdgeInsets.only(top: 8, bottom: 8),
    expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
    title: const Text('Type it by hand instead'),
    children: [
      const _Words(
        'The other device shows both of these under "Show the code", then '
        '"Type it by hand".',
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _server,
        keyboardType: TextInputType.url,
        textInputAction: TextInputAction.next,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: 'Server address',
          errorText: _serverProblem,
          errorMaxLines: 4,
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _key,
        autocorrect: false,
        enableSuggestions: false,
        minLines: 1,
        maxLines: 4,
        keyboardType: TextInputType.text,
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _use(),
        decoration: InputDecoration(
          labelText: 'Key',
          helperText: 'Gaps do not matter.',
          errorText: _keyProblem,
          errorMaxLines: 4,
        ),
      ),
      const SizedBox(height: 12),
      OutlinedButton(onPressed: _use, child: const Text('Use this key')),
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

  /// Makes the key, or says why not.
  ///
  /// Apart from [_start] on purpose. Written as one function, the release build
  /// for the web came out reading a variable that did not exist, and stopped
  /// there with the key made and nobody told. Tests do not see that: they do
  /// not run the compiled JavaScript.
  Future<String?> _makeKey() async {
    final server = ref.read(syncBaseUrlProvider);
    final page = ref.read(pageAddressProvider);
    final pairing = ref.read(pairingProvider);
    final health = await ref.read(serverCheckProvider)(server);
    if (!health.reachable) {
      return 'Could not reach the server. ${unreachableHint(server, page: page)}';
    }
    // Left while the server was being asked: then it is not wanted any more.
    if (!mounted) return '';
    try {
      await pairing.startFresh();
      return null;
    } on PairingCodeException catch (error) {
      return error.message;
    } on StateError catch (error) {
      // No secure source of random numbers, so no key worth having.
      return error.message;
    }
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    // Held on to: making the key turns the screen over to showing the code, and
    // takes this half of it away before there is a chance to say so.
    final started = widget.onStarted;
    final problem = await _makeKey();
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
      _Heading(
        isComputer
            ? 'Bring your clothes from your phone'
            : 'Or start from this device',
      ),
      _Words(
        isComputer
            ? 'Shows a code here for your phone to scan. Your phone then sends '
                  'its clothes and photos to your server, and they appear on '
                  'this computer. Your phone keeps everything.'
            : 'Keeps a copy of this wardrobe on your server, and gives you a '
                  'code for your other devices.',
      ),
      const SizedBox(height: 16),
      if (ref.watch(serverMissingProvider)) ...[
        const _Words('First, where is the server?'),
        const SizedBox(height: 12),
        const ServerAddressForm(),
      ] else ...[
        _Server(ref.watch(syncBaseUrlProvider)),
        const SizedBox(height: 12),
        if (isComputer)
          FilledButton.icon(
            onPressed: _busy ? null : _start,
            icon: const Icon(Icons.qr_code_2),
            label: Text(
              _busy ? 'Checking the server…' : 'Show a code for my phone',
            ),
          )
        else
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

  /// Why it could not be saved, which takes a browser that is out of room.
  String? _problem;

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
    setState(() {
      _applying = true;
      _problem = null;
    });
    try {
      if (await ref.read(pairingProvider).apply(widget.code)) {
        return await widget.onUsed();
      }
    } on Object catch (error) {
      _problem = 'This device could not save the link. $error';
    }
    if (mounted) setState(() => _applying = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_applying) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Linking this device'),
      );
    }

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

    // Null while it is being counted, or cannot be: then say what would happen
    // to any there are, and never that there are none.
    final garments = ref.watch(ownedCountProvider).valueOrNull;
    final blocked = browserBlocks(
      widget.code.server,
      ref.watch(pageAddressProvider),
    );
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
            if (!linked && garments != 0)
              '${switch (garments) {
                    null => 'Any garments',
                    1 => 'The 1 garment',
                    final many => 'The $many garments',
                  }} here will be sent there and joined with the wardrobe it '
                  'holds. Neither replaces the other: both devices end up with '
                  'everything. Something you added separately on each will be '
                  'there twice, and you can delete one. Joining cannot be '
                  'undone.'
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
        if (!linked && garments != 0) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: ref.watch(backupControllerProvider).busy
                ? null
                : () => ref.read(backupControllerProvider.notifier).save(),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Save a backup first'),
          ),
          const BackupActivityView(),
        ],
        const SizedBox(height: 12),
        if (blocked) ...[
          const _Problem(
            'This app was opened over https://, and a browser will not let it '
            'talk to the http:// address in this code. Nothing has been '
            'changed. $httpsAdvice Change it on the other device, then make a '
            'new code.',
          ),
          FilledButton(
            onPressed: widget.onCancel,
            child: const Text('Go back'),
          ),
        ] else
          ..._question(context),
      ],
    );
  }

  /// The warning, the tick and the way on.
  List<Widget> _question(BuildContext context) => [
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
    if (_problem case final problem?) _Problem(problem),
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
  ];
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
          'Do you open Washing Advice from your Home Screen? That app can keep '
          'a wardrobe of its own, apart from this browser, and linking here '
          'would not link it. Open the app there instead, go to Settings, Sync, '
          'Link a device, and press Scan the code. Or copy the code here and '
          'paste it there.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 10),
        FilledButton.tonalIcon(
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
  const _Share({required this.shown, required this.onProblem});

  /// Whether to open with the code already on screen.
  final bool shown;
  final ValueChanged<String?> onProblem;

  @override
  ConsumerState<_Share> createState() => _ShareState();
}

class _ShareState extends ConsumerState<_Share> {
  late bool _shown = widget.shown;

  /// The other device has used the code, and its clothes are here.
  bool _came = false;

  /// Kept as it is when the code beside it goes.
  final _arrivals = GlobalKey();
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
        ? 'Your server address starts with http://. A browser will not let the '
              'web app use one of those, so this code is only good for the '
              'desktop or phone app on your home network. For the web app: '
              '$httpsAdvice'
        : null;

    final arrivals = _Arrivals(
      key: _arrivals,
      onArrived: () => setState(() => _came = true),
      onTimeUp: () => setState(() => _shown = false),
    );
    // The code has done its work, and is a key: it is put away.
    if (_came) return arrivals;

    final instructions = [
      const _Heading('Link another device'),
      const _Words(
        'On a phone, open Washing Advice, go to Settings, Sync, Link a '
        'device, and press Scan the code. On a computer, copy the code, send '
        'it to yourself, and paste it in the same place.',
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
      if (_shown) ...[const SizedBox(height: 12), arrivals],
    ];

    final square = [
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
      if (_shown)
        ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
          title: const Text('Type it by hand'),
          children: [
            const _Words(
              'On the other device choose "Type it by hand instead", and '
              'give it the server address above and this key.',
            ),
            const SizedBox(height: 8),
            InsetPanel(child: SelectableText(code.typedKey)),
          ],
        ),
    ];

    if (MediaQuery.sizeOf(context).width < _wideShare) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...instructions, const SizedBox(height: 16), ...square],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: instructions,
          ),
        ),
        const SizedBox(width: 40),
        SizedBox(
          width: 320,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: square,
          ),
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

/// Watches for the other device while the code is on screen.
///
/// Nothing tells this device that its code has been used, and a sync by itself
/// waits for the app to be opened or come back to. Somebody who has just
/// scanned the code is looking at this screen and doing neither.
class _Arrivals extends ConsumerStatefulWidget {
  const _Arrivals({required this.onArrived, required this.onTimeUp, super.key});

  /// The first of the other device's clothes are here.
  final VoidCallback onArrived;

  /// Nobody came. The code is a key, and is not left on show for the evening.
  final VoidCallback onTimeUp;

  @override
  ConsumerState<_Arrivals> createState() => _ArrivalsState();
}

class _ArrivalsState extends ConsumerState<_Arrivals> {
  static const _every = Duration(seconds: 5);

  /// How long to go on with nothing new.
  static const _patience = Duration(minutes: 10);

  late Timer _next = Timer(_every, _look);
  Duration _quiet = Duration.zero;

  /// How many garments there were before the code was shown.
  int? _before;
  int _arrived = 0;

  /// Photographs the other device has yet to send.
  bool _photosToCome = false;
  String? _problem;

  @override
  void initState() {
    super.initState();
    _next;
    unawaited(_count());
  }

  @override
  void dispose() {
    _next.cancel();
    super.dispose();
  }

  Future<void> _count() async {
    final now = await ref
        .read(wardrobeRepositoryProvider)
        .count(const WardrobeQuery.owned());
    if (!mounted) return;
    final before = _before ??= now;
    if (now - before > _arrived) {
      if (_arrived == 0) widget.onArrived();
      setState(() => _arrived = now - before);
      _quiet = Duration.zero;
    }
  }

  Future<void> _look() async {
    // One already out, sending this device's own photographs perhaps, is left
    // to finish. What it brought is counted all the same.
    await ref.read(syncControllerProvider.notifier).run();
    if (!mounted) return;
    await _count();
    if (!mounted) return;

    switch (ref.read(syncControllerProvider)) {
      case SyncDone(:final photos):
        if (photos.received > 0) _quiet = Duration.zero;
        setState(() {
          _problem = null;
          _photosToCome = photos.elsewhere + photos.unfinished > 0;
        });
      case SyncFailed(:final message, :final isRetryable):
        setState(() => _problem = message);
        if (!isRetryable) return;
      case _:
        break;
    }

    _quiet += _every;
    if (_quiet >= _patience) return widget.onTimeUp();
    _next = Timer(_every, _look);
  }

  @override
  Widget build(BuildContext context) {
    final photos =
        _photosToCome || ref.watch(syncControllerProvider) is SyncRunning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_problem case final problem?)
          _Problem(problem)
        else
          Semantics(
            liveRegion: true,
            child: InsetPanel(
              child: Row(
                children: [
                  Icon(
                    _arrived == 0 ? Icons.hourglass_empty : Icons.check_circle,
                    color: context.rinse.textAccent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _arrived == 0
                          ? 'Waiting for your other device. Keep this page '
                                'open.'
                          : '${_arrived == 1 ? '1 garment has' : '$_arrived garments have'} '
                                'arrived.'
                                '${photos ? ' Photos are still coming: keep the '
                                          'app open on your other device.' : ''}',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (_arrived > 0) ...[
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => context.go('/'),
            child: const Text('See my wardrobe'),
          ),
        ],
      ],
    );
  }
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
