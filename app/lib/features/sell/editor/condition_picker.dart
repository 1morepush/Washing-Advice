/// Depop's five condition labels, as chips, with what each one means.
///
/// Depop asks for a condition as a pick from five fixed words, and the words
/// are not self-explanatory: "Like new" and "Used - Excellent" are a judgement
/// apart, and a seller who guesses will guess generously. So each word carries
/// the meaning Depop gives it, under the chips for the one that is picked and
/// in a sheet for all five. Nothing is picked for the person: grading
/// something is the seller's word, and a condition filled in silently is a
/// promise made to a buyer on nobody's say-so.
library;

import 'package:flutter/material.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import 'edit_session.dart';
import 'fields.dart';

class ConditionPicker extends StatelessWidget {
  const ConditionPicker({
    required this.listing,
    required this.session,
    super.key,
  });

  final Listing listing;
  final ListingEditSession session;

  void _pick(DepopCondition condition, bool picked) => session.edit(
    (listing) => picked
        ? listing.copyWith(condition: condition)
        : listing.copyWith(clearCondition: true),
  );

  @override
  Widget build(BuildContext context) {
    final picked = listing.condition;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SubHeading('Condition'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final condition in DepopCondition.values)
              ChoiceChip(
                label: Text(condition.label),
                tooltip: condition.meaning,
                selected: picked == condition,
                onSelected: (on) => _pick(condition, on),
              ),
          ],
        ),
        const SizedBox(height: 8),
        QuietText(
          picked == null
              ? 'Pick the one that fits. It goes in the description.'
              : '${picked.label}: ${picked.meaning}.',
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            style: inlineTextButton,
            onPressed: () => _showMeanings(context),
            child: const Text('What do these mean?'),
          ),
        ),
      ],
    );
  }

  Future<void> _showMeanings(BuildContext context) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (context) => SafeArea(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Text(
                    "Depop's conditions",
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                for (final condition in DepopCondition.values)
                  ListTile(
                    title: Text(condition.label),
                    subtitle: Text(condition.meaning),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      );
}
