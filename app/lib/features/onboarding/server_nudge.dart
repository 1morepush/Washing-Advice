/// Saying that a server is needed, at the moment one is.
///
/// Both of these are nothing at all once there is a server, and in the demo.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/settings.dart';

const serverSetupRoute = '/server';

/// Whether the app is waiting to be told where its server is.
final serverMissingProvider = Provider<bool>(
  (ref) => ref.watch(liveAppProvider) && !ref.watch(serverConfiguredProvider),
);

/// At the top of the "how do you want to add it" sheet.
class ServerNeededTile extends ConsumerWidget {
  const ServerNeededTile({required this.onTap, super.key});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(serverMissingProvider)) return const SizedBox.shrink();
    return ListTile(
      leading: const Icon(Icons.dns_outlined),
      title: const Text('Set up a server first'),
      subtitle: const Text(
        'Photographs are read by a server, and this device has not been told '
        'where one is.',
      ),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

/// Under "Your wardrobe is empty".
class ServerSetupButton extends ConsumerWidget {
  const ServerSetupButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(serverMissingProvider)
      ? OutlinedButton(
          onPressed: () => context.push(serverSetupRoute),
          child: const Text('Set up a server'),
        )
      : const SizedBox.shrink();
}
