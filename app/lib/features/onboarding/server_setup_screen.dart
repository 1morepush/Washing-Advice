/// Telling the app where its server is, with the reason why.
///
/// The second and last page of a fresh start, and where the wardrobe sends
/// somebody who is about to take a photograph that would have nowhere to go.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../widgets/back_navigation.dart';
import '../../widgets/rinse_kit.dart';
import '../settings/server_address.dart';
import '../sync/link_screen.dart' show linkRoute;
import 'setup_page.dart';

class ServerSetupScreen extends ConsumerStatefulWidget {
  const ServerSetupScreen({this.firstRun = false, super.key});

  /// Arrived from the welcome, so the way on is into the app rather than back.
  final bool firstRun;

  @override
  ConsumerState<ServerSetupScreen> createState() => _ServerSetupScreenState();
}

class _ServerSetupScreenState extends ConsumerState<ServerSetupScreen> {
  bool _reached = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    void leave() => widget.firstRun ? context.go('/') : context.backOr('/');

    return Scaffold(
      appBar: ReadableAppBar(
        width: setupPageWidth,
        leading: widget.firstRun ? null : backLeading(context, '/'),
        automaticallyImplyLeading: !widget.firstRun,
        title: const AppBarTitle('Connect a server'),
      ),
      body: SetupPage(
        children: [
          Text(
            'Photographs are read by a small server, which you or somebody you '
            'trust runs. If you were given its address, put it here.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'You can do this later, in Settings. Until then you can look '
            'around and restore a backup, but not add clothes from photos or '
            'ask for advice.',
            style: quiet,
          ),
          const SizedBox(height: 20),
          ServerAddressForm(
            onChecked: (reached) => setState(() => _reached = reached),
          ),
          const SizedBox(height: 24),
          if (_reached)
            FilledButton(onPressed: leave, child: const Text('Done'))
          else
            OutlinedButton(onPressed: leave, child: const Text('Not now')),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => context.push(linkRoute),
            child: const Text(
              'My other device has one. Link to it instead',
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );
  }
}
