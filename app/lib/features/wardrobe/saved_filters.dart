/// Searches kept under a name, one tap away on the Wardrobe.
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/settings.dart';
import '../outfits/saved_outfits.dart' show askForOutfitName;

/// Kept on this phone and in its backup.
final savedFiltersProvider =
    StateNotifierProvider<SavedFilters, List<SavedFilter>>(SavedFilters.new);

class SavedFilters extends StateNotifier<List<SavedFilter>> {
  SavedFilters(this._ref) : super(_read(_ref));

  final Ref _ref;

  static List<SavedFilter> _read(Ref ref) {
    try {
      return ref.watch(settingsStoreProvider).savedFilters;
    } on StateError {
      // A screen built without the app around it, as a test builds the
      // Wardrobe: nothing was ever saved.
      return const [];
    }
  }

  /// Saves [query] as [name], in place of one already called that.
  Future<void> put(String name, WardrobeQuery query) => _keep([
    for (final filter in state)
      if (filter.name.toLowerCase() != name.toLowerCase()) filter,
    SavedFilter(name: name, query: query),
  ]);

  Future<void> remove(SavedFilter gone) => _keep([
    for (final filter in state)
      if (filter.name != gone.name) filter,
  ]);

  Future<void> _keep(List<SavedFilter> filters) async {
    state = filters;
    await _ref.read(settingsStoreProvider).setSavedFilters(filters);
  }
}

/// A name for [query] made of what it asks for: "Darks tops, winter".
String describeFilter(WardrobeQuery query) {
  final what = [
    if (query.favoritesOnly) 'favorite',
    if (query.lifecycleStates.singleOrNull == LifecycleState.active) 'clean',
    for (final colour in query.colorClasses) colour.label.toLowerCase(),
    for (final brand in query.brands) brand,
    for (final fiber in query.fibers) fiber.label.toLowerCase(),
    for (final category in query.categories) category.label.toLowerCase(),
    for (final season in query.seasons) season.label.toLowerCase(),
    if (query.neverWorn) 'never worn',
    if (query.needsCareTagScan) 'needs a label',
    if (query.text case final String text when text.trim().isNotEmpty)
      text.trim(),
  ].take(4).join(' ');
  return what.isEmpty ? 'My filter' : what[0].toUpperCase() + what.substring(1);
}

/// Asks for a name and keeps the filters that are on. Run from the filter sheet,
/// which it closes: the new button is on the screen underneath, and the message
/// saying so would cover the sheet's own.
Future<void> saveCurrentFilter(BuildContext context, WidgetRef ref) async {
  final query = ref.read(wardrobeQueryProvider);
  final filters = ref.read(savedFiltersProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);
  final sheet = Navigator.of(context);
  final name = await askForOutfitName(
    context,
    title: 'Save this filter',
    initial: describeFilter(query),
    hint: 'Gym clothes, winter jumpers…',
  );
  if (name == null) return;
  final said = name.trim().isEmpty ? describeFilter(query) : name.trim();
  await filters.put(said, query);
  if (sheet.mounted) sheet.pop();
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text('$said is now a button on the Wardrobe.')),
    );
}
