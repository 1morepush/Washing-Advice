import 'package:flutter/material.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

/// "What was it for?", as one optional row of chips.
///
/// The answer is what teaches outfit ideas which clothes go where, so the row
/// says why it is asking. Tapping the chosen chip again takes it back.
class OccasionPicker extends StatelessWidget {
  const OccasionPicker({
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final Occasion? selected;
  final ValueChanged<Occasion?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            'What was it for? Optional; it teaches your outfit ideas.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              for (final occasion in Occasion.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(occasion.label),
                    selected: occasion == selected,
                    onSelected: (on) => onChanged(on ? occasion : null),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
