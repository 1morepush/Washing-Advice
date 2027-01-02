/// How many times one garment is worn before it goes in the wash.
///
/// The app has a usual number for each kind of garment; this is where somebody
/// who washes their jeans every other time says so.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../widgets/wide_layout.dart';

/// "After 6 wears", for the garment's page and the choices in the sheet.
String washAfterWords(int? limit) => switch (limit) {
  null => 'Only when you say',
  1 => 'After every wear',
  final int n => 'After $n wears',
};

/// The same with where it has got to: "After 6 wears, worn twice since".
String washAfterStatus(WardrobeItem item) {
  final limit = item.wearLimit;
  final since = item.usage.wearsSinceWash;
  return [
    washAfterWords(limit),
    if (limit != null && limit > 1 && since > 0)
      switch (since) {
        1 => 'worn once since the last',
        2 => 'worn twice since the last',
        _ => 'worn $since times since the last',
      },
  ].join(', ');
}

/// Asks, and stores the answer.
Future<void> changeWashAfter(BuildContext context, WardrobeItem item) async {
  final container = ProviderScope.containerOf(context, listen: false);
  // -1 for "the usual", since a dismissed sheet is null.
  final chosen = await showSheet<int>(
    context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _Choices(item: item),
  );
  if (chosen == null) return;
  final repository = container.read(wardrobeRepositoryProvider);
  // The stored garment, and not the one the page was drawn with.
  final now = await repository.liveById(item.id);
  if (now == null) return;
  await repository.save(
    now.copyWith(
      wearsBeforeWash: chosen < 0 ? null : chosen,
      clearWearsBeforeWash: chosen < 0,
      updatedAt: DateTime.now(),
    ),
  );
  container.invalidate(itemProvider(item.id));
}

class _Choices extends StatelessWidget {
  const _Choices({required this.item});

  final WardrobeItem item;

  static const _offered = [1, 2, 3, 4, 5, 6, 8, 10, 15, 20];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final own = item.wearsBeforeWash;
    final usual = usualWearsBeforeWash(item.type.value);
    final offered = {..._offered, if (own != null && own > 0) own}.toList()
      ..sort();

    Widget chip(String label, int value, {required bool selected}) =>
        ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) => Navigator.of(context).pop(value),
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'How many wears before a wash?',
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'When you log it as worn, it goes in the basket on that wear and '
              'stays in the wardrobe before then.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                chip(
                  usual == null ? 'Usual (never)' : 'Usual ($usual)',
                  -1,
                  selected: own == null,
                ),
                for (final n in offered) chip('$n', n, selected: own == n),
                chip('Only when I say', 0, selected: own == 0),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
