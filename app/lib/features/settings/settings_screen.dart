/// Settings.
library;

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/back_navigation.dart';
import '../backup/backup_section.dart';
import '../sync/sync_section.dart';
import 'appearance_section.dart';
import 'look_section.dart';
import 'cutouts_section.dart';
import 'earlier_versions_section.dart';
import 'machine_section.dart';
import 'nudge_section.dart';
import 'patch_notes.dart';
import 'sorting_section.dart';
import 'server_address.dart';
import 'setting_info.dart';
import 'update_section.dart';
import 'weather_section.dart';
import '../weather/weather_providers.dart';
import '../../widgets/wide_layout.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  /// Each group stays in its column, so that one opening up, or the notes at
  /// the end, never sends another across the page.
  static int _columnOf(int index, int columns) => columns > 2
      ? const [0, 0, 1, 1, 1, 2, 2, 2, 2, 2][index]
      : const [0, 0, 0, 1, 1, 1, 1, 1, 1, 1][index];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: ReadableAppBar(
        width: wideWidth,
        // Opened from More there is a screen to go back to and the app bar
        // draws its own arrow; opened by address, with nothing beneath it, a
        // button to More instead of no way out.
        leading: backLeading(context, '/more'),
        title: const Text('Settings'),
      ),
      body: ReadableList(
        width: wideWidth,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        // Titled in the app bar; the groups carry their own headings.
        children: [
          CardColumns(
            gap: 0,
            columnOf: _columnOf,
            children: [
              // In the order a person reaches for them: how it looks, how the
              // laundry is run, when it nags, then the things set once and left.
              SettingsGroup(
                title: 'Appearance',
                value: appearanceValue(ref.watch(appearanceProvider)),
                info: appearanceInfo,
                children: const [AppearanceSection(), LookSection()],
              ),

              const SettingsGroup(title: 'Layout', children: [LayoutSection()]),

              SettingsGroup(
                title: 'Washing and drying',
                children: [
                  TitleWithInfo(
                    'Your machines',
                    style: theme.textTheme.titleMedium,
                    info:
                        'Used to turn "40°C, gentle, low spin" into the program '
                        'actually printed on your dial. Optional — without them '
                        'the app still says what each load needs, it just cannot '
                        'name the setting.',
                  ),
                  const SizedBox(height: 4),
                  const MachineSection(kind: MachineKind.washer),
                  const SizedBox(height: 16),
                  const MachineSection(kind: MachineKind.dryer),
                  const RowDivider(),
                  const SortingSection(),
                ],
              ),

              const SettingsGroup(
                title: 'Reminders',
                children: [NudgeSection()],
              ),

              SettingsGroup(
                title: 'Weather',
                value: weatherValue(
                  on: ref.watch(weatherOnProvider),
                  place: ref.watch(weatherPlaceProvider),
                ),
                info: weatherInfo,
                children: const [WeatherSection()],
              ),

              const SettingsGroup(
                title: 'Sync',
                info: syncInfo,
                children: [SyncSection()],
              ),

              const SettingsGroup(
                title: 'Cutouts',
                info: cutoutsInfo,
                children: [CutoutsSection()],
              ),

              const SettingsGroup(
                title: 'Backup',
                info: backupInfo,
                children: [BackupSection()],
              ),

              // The things that are set once, or only when something is wrong.
              SettingsGroup(
                title: 'Advanced',
                children: [
                  const ServerAddressRow(),
                  // Clearing a stale cache and going back a version are both things
                  // a browser needs. An Android build has neither.
                  if (kIsWeb) ...[
                    const RowDivider(),
                    const UpdateSection(),
                    const RowDivider(),
                    const EarlierVersionsSection(),
                  ] else if (defaultTargetPlatform ==
                      TargetPlatform.windows) ...[
                    // Where the next one is downloaded from. There is no cache to
                    // clear, and an earlier build is an earlier download.
                    const RowDivider(),
                    const UpdateSection(),
                  ],
                ],
              ),

              // Under the update button's group, and not behind the same
              // `kIsWeb`: the notes are how anyone tells which version they have,
              // which is worth having whether or not there is a cache to clear.
              const SettingsGroup(title: 'About', children: [PatchNotes()]),
            ],
          ),
        ],
      ),
    );
  }
}
