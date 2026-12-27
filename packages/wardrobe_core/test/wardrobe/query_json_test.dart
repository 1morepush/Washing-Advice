import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  test('a filter comes back as it was saved', () {
    const query = WardrobeQuery(
      categories: {ItemCategory.top},
      colorClasses: {ColorClass.darks},
      seasons: {Season.winter},
      brands: {'Nike'},
      fibers: {Fiber.wool},
      lifecycleStates: {LifecycleState.active},
      text: 'hoodie',
      favoritesOnly: true,
      sort: WardrobeSort.mostWorn,
    );
    expect(WardrobeQuery.fromJson(query.toJson()), query);
    expect(
      WardrobeQuery.fromJson(const WardrobeQuery().toJson()),
      const WardrobeQuery(),
    );
  });

  test('what this version does not know is left out, and the rest kept', () {
    final query = WardrobeQuery.fromJson(const {
      'categories': ['top', 'spacesuit', 3],
      'seasons': 'winter',
      'sort': 'byVibes',
      'text': 7,
    });
    expect(query, const WardrobeQuery(categories: {ItemCategory.top}));
  });
}
