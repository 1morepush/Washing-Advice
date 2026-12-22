import 'package:test/test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

void main() {
  test('a filter on where things were made is a different query', () {
    const everything = WardrobeQuery.everyday();
    final portugal = everything.copyWith(countries: {'Portugal'});

    // Left out of `==`, the filter sheet took this for the unfiltered view and
    // did not offer to clear it.
    expect(portugal, isNot(everything));
    expect(portugal, everything.copyWith(countries: {'Portugal'}));
  });
}
