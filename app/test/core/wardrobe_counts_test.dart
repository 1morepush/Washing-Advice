/// The figures kept beside the wardrobe, which must move when it does.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wardrobe_core/wardrobe_core.dart';
import 'package:washing_advice/core/providers.dart';

import '../support/fixtures.dart';

void main() {
  test('a garment added is counted, and its brand offered', () async {
    final repository = InMemoryWardrobeRepository();
    final container = ProviderContainer(
      overrides: [wardrobeRepositoryProvider.overrideWithValue(repository)],
    );
    addTearDown(container.dispose);
    container
      ..listen(ownedCountProvider, (_, _) {})
      ..listen(knownBrandsProvider, (_, _) {})
      ..listen(knownCountriesProvider, (_, _) {});
    expect(await container.read(ownedCountProvider.future), 0);
    expect(await container.read(knownBrandsProvider.future), isEmpty);
    expect(await container.read(knownCountriesProvider.future), isEmpty);

    await repository.save(
      confidentItem(id: 'a', name: 'Shirt').copyWith(
        brand: Confident.fromUser('Nike'),
        countryOfOrigin: Confident.fromUser('Portugal'),
      ),
    );
    await pumpEventQueue();

    expect(await container.read(ownedCountProvider.future), 1);
    expect(await container.read(knownBrandsProvider.future), ['Nike']);
    expect(await container.read(knownCountriesProvider.future), ['Portugal']);
  });
}
