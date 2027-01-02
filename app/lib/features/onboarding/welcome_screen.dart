/// The first thing a new person sees, once.
///
/// One page and three ways on. It says what the app does, where the clothes are
/// kept, and then gets out of the way: a tour would be read by nobody, and the
/// only question that matters here is whether there is already a wardrobe
/// somewhere else to bring over.
library;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/settings.dart';
import '../../core/theme.dart';
import '../../widgets/rinse_kit.dart';
import '../backup/backup_controller.dart';
import '../backup/backup_section.dart';
import '../sync/link_screen.dart'
    show isComputer, linkRoute, phoneBrowserTabProvider;
import 'server_nudge.dart';
import 'setup_page.dart';

const welcomeRoute = '/welcome';

class WelcomeScreen extends ConsumerWidget {
  const WelcomeScreen({super.key});

  /// Leaves for good: the welcome has done its job whichever way out is taken.
  Future<void> _leave(BuildContext context, WidgetRef ref, String to) async {
    await ref.read(settingsStoreProvider).setWelcomed();
    if (context.mounted) context.go(to);
  }

  Future<void> _restore(BuildContext context, WidgetRef ref) async {
    final done = await restoreFromFile(context, ref);
    // Stays when it was called off or failed: the page says why, and the other
    // two ways on are still there.
    if (done != null && context.mounted) await _leave(context, ref, '/');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final busy = ref.watch(backupControllerProvider.select((s) => s.busy));
    final needsServer = ref.watch(serverMissingProvider);

    return Scaffold(
      appBar: ReadableAppBar(
        width: setupPageWidth,
        automaticallyImplyLeading: false,
        actions: [
          TextButton(
            onPressed: busy ? null : () => _leave(context, ref, '/'),
            child: const Text('Skip'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SetupPage(
        children: [
          const Center(
            child: IconBadge(Icons.local_laundry_service_outlined, size: 96),
          ),
          const SizedBox(height: 20),
          Semantics(
            header: true,
            child: Text(
              'Welcome to Washing Advice',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 24),
          // Somebody whose clothes are all in the app on their Home Screen can
          // land here from a link, and must not think they have gone.
          if (ref.watch(phoneBrowserTabProvider)) ...[
            InsetPanel(
              child: Text(
                'Already have this app on your Home Screen? Open it from '
                'there. It can keep a wardrobe of its own, which this browser '
                'does not show. If you are new, add this page to your Home '
                'Screen first and start from that icon.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 20),
          ],
          const _Point(
            icon: Icons.photo_camera_outlined,
            title: 'Photograph your clothes',
            text:
                'And their care labels. The app works out what each one is and '
                'how it likes to be washed.',
          ),
          const _Point(
            icon: Icons.local_laundry_service_outlined,
            title: 'Get told which loads to run',
            text: 'What can share a drum, and the program to put it on.',
          ),
          const _Point(
            icon: Icons.lock_outline,
            title: 'Your wardrobe stays on this device',
            text: kIsWeb
                ? 'It is kept in this browser. There is no account. Photos go '
                      'to the server you choose only to be read, and a copy is '
                      'kept there only if you turn on sync.'
                : 'There is no account. Photos go to the server you choose '
                      'only to be read, and a copy is kept there only if you '
                      'turn on sync.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: busy
                ? null
                : () => _leave(
                    context,
                    ref,
                    // Straight in, when the build already knows its server.
                    needsServer ? '$serverSetupRoute?first=1' : '/',
                  ),
            child: const Text('Start fresh'),
          ),
          const SizedBox(height: 8),
          // Pushed, and not recorded as seen until it is done: somebody who
          // backs out of linking comes back to the other choices.
          OutlinedButton.icon(
            onPressed: busy ? null : () => context.push(linkRoute),
            icon: const Icon(Icons.devices_outlined),
            label: Text(
              isComputer
                  ? 'Bring my clothes from my phone'
                  : 'Link to my other device',
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _restore(context, ref),
            icon: const Icon(Icons.upload_file_outlined),
            label: const Text('Restore a backup'),
          ),
          const BackupActivityView(),
        ],
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: context.rinse.textAccent),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
