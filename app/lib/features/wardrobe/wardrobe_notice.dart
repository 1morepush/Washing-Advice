/// The one thing the Wardrobe has to say, if it has anything.
///
/// A backup that is due, old cutouts worth redoing, clean socks running out, a
/// season that has turned: each is a card, each is worth saying, and stacked they took half the screen
/// and pushed the clothes off it. So one shows at a time, the most important
/// first, and answering it lets the next one in.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../backup/backup_card.dart';
import '../backup/backup_controller.dart';
import '../laundry/wash_nudge_card.dart';
import 'recut_card.dart';
import 'redo_cutouts_controller.dart';
import 'swap_card.dart';

class WardrobeNotice extends ConsumerWidget {
  const WardrobeNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Something under way keeps its place until it has been read.
    if (ref.watch(redoCutoutsProvider) is! RedoIdle) return const RecutCard();
    // A lost wardrobe outranks an untidy one.
    if (ref.watch(showBackupCardProvider) ||
        ref.watch(backupControllerProvider.select((state) => state.busy))) {
      return const BackupCard();
    }
    if (ref.watch(oldCutoutCountProvider) > 0) return const RecutCard();
    if (ref.watch(washNudgesProvider).isNotEmpty) return const WashNudgeCard();
    return const SwapCard();
  }
}
