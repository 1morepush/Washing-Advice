/// The outfits the user has kept.
///
/// Distinct from the suggestions beside them: a suggestion is the app's
/// proposal and is regenerated every time the screen is opened, while these
/// are the user's own decisions and must look and behave like something they
/// own — nameable, renameable, deletable, and not silently reshuffled.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/photo_viewer.dart';
import '../../widgets/state_view.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/status_message.dart';
import 'outfit_controller.dart';
import 'outfit_picture.dart';
import '../history/wear_log.dart';
import '../../widgets/wide_layout.dart';

class SavedOutfitsTab extends ConsumerWidget {
  const SavedOutfitsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedOutfitsProvider);

    return saved.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => StatusMessage.failure(
        title: 'Could not load your saved outfits',
        error: error,
      ),
      data: (outfits) => outfits.isEmpty
          ? const _Empty()
          : LayoutBuilder(
              builder: (context, constraints) {
                // In rows, not one tall CardColumns: however many there are,
                // only the ones on screen are built.
                final across = isWide(context)
                    ? (math.min(constraints.maxWidth, wideWidth) /
                              MediaQuery.textScalerOf(context).scale(430))
                          .floor()
                          .clamp(1, 3)
                    : 1;
                return ListView.builder(
                  padding:
                      const EdgeInsets.fromLTRB(16, 8, 16, 32) +
                      readableMargin(constraints.maxWidth, content: wideWidth),
                  itemCount: (outfits.length / across).ceil(),
                  itemBuilder: (_, row) => across == 1
                      ? _SavedCard(outfit: outfits[row])
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 16,
                          children: [
                            for (var i = 0; i < across; i++)
                              Expanded(
                                child: switch (outfits.elementAtOrNull(
                                  row * across + i,
                                )) {
                                  final Outfit outfit => _SavedCard(
                                    outfit: outfit,
                                  ),
                                  null => const SizedBox.shrink(),
                                },
                              ),
                          ],
                        ),
                );
              },
            ),
    );
  }
}

class _SavedCard extends ConsumerWidget {
  const _SavedCard({required this.outfit});

  final Outfit outfit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final items = ref
        .watch(savedOutfitItemsProvider)
        .whenData((byId) => itemsOfOutfit(outfit, byId));
    final controller = ref.read(outfitControllerProvider);

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        outfit.name,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        _subtitleFor(outfit),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  onSelected: (choice) async {
                    if (choice == 'picture') {
                      final list = items.valueOrNull;
                      if (list == null || list.isEmpty) return;
                      await showOutfitPicture(
                        context,
                        items: list,
                        title: outfit.name,
                      );
                      return;
                    }
                    if (choice == 'delete') {
                      await controller.delete(outfit.id);
                      return;
                    }
                    if (!context.mounted) return;
                    final name = await _askForName(
                      context,
                      title: 'Rename outfit',
                      initial: outfit.name,
                    );
                    if (name != null) await controller.rename(outfit, name);
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'picture',
                      child: Text('Make a picture'),
                    ),
                    PopupMenuItem(value: 'rename', child: Text('Rename')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 88,
              child: items.when(
                loading: () => const SizedBox.shrink(),
                error: (error, _) => Text(
                  'Could not load these garments.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                data: (list) => ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (_, index) {
                    final item = list[index];
                    return InkWell(
                      onTap: () => context.push('/item/${item.id.value}'),
                      borderRadius: context.rinse.tileBorderRadius,
                      child: Tooltip(
                        message: item.displayName,
                        child: EnlargeOnTap(
                          item: item,
                          onLongPress: true,
                          child: ItemThumbnail(item: item, size: 84),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: () => wearWithUndo(
                  context,
                  ids: outfit.itemIds,
                  action: () => controller.wear(outfit),
                  alsoUndo: () => controller.unwear(outfit),
                ),
                icon: const Icon(Icons.checkroom_outlined, size: 18),
                label: const Text('Wearing this'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The occasion, and how often this combination has actually been chosen.
///
/// Worth showing because it is the one number a per-item history cannot
/// produce: the log knows the tee and the jeans were worn on the same day, not
/// that they were worn together *as this outfit*.
String _subtitleFor(Outfit outfit) {
  final worn = outfit.usage.timesWorn;
  if (worn == 0) return '${outfit.occasion.label} · not worn yet';
  return '${outfit.occasion.label} · worn $worn ${worn == 1 ? 'time' : 'times'}';
}

/// Asks for a name, returning null when the user backs out.
///
/// Shared by saving and renaming so the two cannot drift apart in wording or
/// in what counts as an empty answer.
Future<String?> askForOutfitName(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
}) => _askForName(context, title: title, initial: initial, hint: hint);

Future<String?> _askForName(
  BuildContext context, {
  required String title,
  String initial = '',
  String? hint,
}) => showDialog<String>(
  context: context,
  builder: (_) => _NameDialog(title: title, initial: initial, hint: hint),
);

/// The dialog owns its controller.
///
/// It was a plain function first, disposing the controller as soon as
/// `showDialog` returned. That is one frame too early: the dialog is still
/// running its exit animation and the `TextField` is still reading from the
/// controller, so the dispose threw "used after being disposed" and took the
/// render tree down with it. Tying the lifetime to a `State` is the only
/// version that cannot get this wrong.
class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.title, required this.initial, this.hint});

  final String title;
  final String initial;
  final String? hint;

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _controller,
      autofocus: true,
      decoration: InputDecoration(
        labelText: 'Name',
        hintText: widget.hint ?? 'Saturday, work Mondays, the good jeans…',
      ),
      onSubmitted: (value) => Navigator.of(context).pop(value),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(context).pop(_controller.text),
        child: const Text('Save'),
      ),
    ],
  );
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) => const EmptyView(
    icon: Icons.bookmark_border,
    title: 'Nothing saved yet',
    message:
        'Save a suggestion you like and it will be waiting here — with '
        'a count of how often you actually wear it, which is the one '
        'thing a per-garment history cannot tell you.',
  );
}
