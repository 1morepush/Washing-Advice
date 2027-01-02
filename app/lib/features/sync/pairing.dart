/// Linking this device to another, and undoing it.
///
/// A code can come from anybody: a link in a message opens the app just as the
/// camera does. What one could do to somebody who taps through is quietly send
/// their wardrobe, and every photograph after it, to a stranger. So nothing is
/// applied until the person has seen the server's name and said the code is
/// theirs, and a device that is already linked is never moved by a code at all.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings.dart';
import '../../data/api/ai_gateway.dart';
import '../../data/api/http_sync_remote.dart' show tokenMayTravelTo;
import 'pairing_code.dart';
import 'sync_controller.dart';

/// What using a code would mean for this device.
enum PairingEffect {
  /// Not linked to anything: it joins.
  joins,

  /// Linked already, to this very wardrobe.
  nothing,

  /// The same wardrobe's key at a different address: the server has moved.
  movesServer,

  /// Linked to some other wardrobe. Refused, whatever the person taps: leaving
  /// one is a decision of its own, made in Settings with its own warning.
  refused,
}

/// A code that arrived in a link, waiting for the screen that asks about it.
///
/// Held here, and not in the address, so that the address can be wiped the
/// moment it has been read.
class IncomingCode extends ChangeNotifier {
  String? _text;

  void put(String text) {
    _text = text;
    // Called while the router is working out where to go, which is in the
    // middle of a build, so the screen is told just after it.
    Future.microtask(notifyListeners);
  }

  /// The code, once: taking it is what stops it being asked about again.
  String? take() {
    final text = _text;
    _text = null;
    return text;
  }
}

final incomingCodeProvider = Provider<IncomingCode>((ref) {
  final incoming = IncomingCode();
  ref.onDispose(incoming.dispose);
  return incoming;
});

/// The page this app is running in, and null where it is not a web page.
/// Overridden in tests.
final pageAddressProvider = Provider<Uri?>((ref) => kIsWeb ? Uri.base : null);

/// Whether the browser will refuse to let a page at [page] talk to [server],
/// however well the server is running. This same device is left out: most
/// browsers allow that one.
bool browserBlocks(Uri server, Uri? page) =>
    page?.scheme == 'https' && server.scheme == 'http' && !isLoopback(server);

/// What to do about it, wherever it comes up.
const httpsAdvice =
    'The server needs an https:// address. Tailscale Serve gives one to a '
    'server on your own computer, and a hosted server already has one.';

typedef ServerHealth = ({bool reachable, String status, String? problem});

/// Asks a server whether it is there, without saving it or telling it anything.
/// Overridden in tests.
final serverCheckProvider = Provider<Future<ServerHealth> Function(Uri)>(
  (ref) => (server) async {
    final base = server.path.endsWith('/')
        ? server
        : server.replace(path: '${server.path}/');
    final gateway = AiGateway(baseUrl: base);
    try {
      return await gateway.health();
    } on Object catch (error) {
      // An answer that was not this server's: some other page at that address.
      return (reachable: false, status: 'unreachable', problem: '$error');
    } finally {
      gateway.close();
    }
  },
);

/// Where the web app lives, for the link inside a QR code.
///
/// A desktop or phone build has no address of its own to offer, so it offers
/// the published web app. Somebody hosting their own copy sets this.
const _publishedWebApp = String.fromEnvironment(
  'WEB_APP_URL',
  defaultValue: 'https://1morepush.github.io/Washing-Advice/',
);

final webAppAddressProvider = Provider<Uri>((ref) {
  final published = Uri.parse(_publishedWebApp);
  if (!kIsWeb) return published;
  final here = webAppRoot(Uri.base);
  return isLoopback(here) ? published : here;
});

/// The app's front door, from whichever of its pages is open. An earlier
/// version is served from `v/<version>/` below it, and may not know about links.
@visibleForTesting
Uri webAppRoot(Uri page) => Uri(
  scheme: page.scheme,
  host: page.host,
  port: page.hasPort ? page.port : null,
  path: page.path
      .replaceFirst(RegExp(r'[^/]*$'), '')
      .replaceFirst(RegExp(r'v/[^/]+/$'), ''),
);

class Pairing {
  const Pairing(this._ref);

  final Ref _ref;

  PairingEffect effectOf(PairingCode code) {
    final token = _ref.read(syncTokenProvider);
    if (token == null) return PairingEffect.joins;
    if (token != code.token) return PairingEffect.refused;
    return sameServer(_ref.read(syncBaseUrlProvider), code.server)
        ? PairingEffect.nothing
        : PairingEffect.movesServer;
  }

  /// Uses a code the person has agreed to. False if it may not be.
  ///
  /// Asked again here and not only on the screen: between the question and the
  /// answer another tab may have linked this device to something else.
  Future<bool> apply(PairingCode code) async {
    final effect = effectOf(code);
    if (effect == PairingEffect.refused) return false;
    if (effect == PairingEffect.nothing) return true;

    await _quiet(_ref.read);
    final settings = _ref.read(settingsStoreProvider);
    // The address before the token. The other way round there is a moment when
    // this device holds the new wardrobe's key and the old server's address,
    // and a sync in that moment sends the one to the other.
    await settings.setBackendUrl('${code.server}');
    _ref.read(backendUrlProvider.notifier).state = settings.backendUrl;
    // Also forgets how far the last sync got, which was with another server.
    await _ref.read(syncControllerProvider.notifier).setToken(code.token);
    return true;
  }

  /// Makes this the first device: a new token, for the server already set up.
  Future<void> startFresh() async {
    if (_ref.read(syncTokenProvider) != null) return;
    if (!tokenMayTravelTo(_ref.read(syncBaseUrlProvider))) {
      throw const PairingCodeException(
        'Syncing needs an https:// address, or a server on your own home '
        'network. Over plain http:// anybody in between could read the key to '
        'your wardrobe.',
      );
    }
    await _ref
        .read(syncControllerProvider.notifier)
        .setToken(SyncController.generateToken());
  }

  /// Forgets the token. What is on this device, and on the server, stays.
  Future<void> unlink() =>
      _ref.read(syncControllerProvider.notifier).setToken(null);

  /// This device's own code, or the reason there is not one.
  PairingCode? ownCode() {
    final token = _ref.read(syncTokenProvider);
    if (token == null) return null;
    return PairingCode(
      server: Uri.parse(_ref.read(backendUrlProvider).trim()),
      token: token,
    );
  }
}

final pairingProvider = Provider<Pairing>(Pairing.new);

/// Waits for a sync in progress to finish.
///
/// One that finished after the server had been changed would write down how far
/// it got with the old one, and the new one would never be sent the rest.
Future<void> _quiet(T Function<T>(ProviderListenable<T>) read) async {
  while (read(syncControllerProvider) is SyncRunning) {
    await read(
      syncControllerProvider.notifier,
    ).stream.firstWhere((state) => state is! SyncRunning);
  }
}

/// Saves the server's address, as the settings screen and the setup page do.
///
/// How far the last sync got is a fact about the server it was with. Kept
/// across a move, the new one would only ever be sent what changed since.
Future<void> saveServerAddress(WidgetRef ref, String address) async {
  // Taken first: the screen asking may be gone by the time the wait is over.
  final container = ProviderScope.containerOf(ref.context, listen: false);
  final settings = container.read(settingsStoreProvider);
  await _quiet(container.read);
  final before = settings.backendUrl;
  await settings.setBackendUrl(address);
  if (settings.backendUrl != before) await settings.clearCursors();
  container.read(backendUrlProvider.notifier).state = settings.backendUrl;
  // The same address, newly chosen, is still a choice.
  container.invalidate(serverConfiguredProvider);
}
