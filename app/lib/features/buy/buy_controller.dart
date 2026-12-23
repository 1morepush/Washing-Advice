/// "Should I buy this?": from a photograph or a link to a garment to judge.
///
/// The garment is a draft like the one a scan makes, and is never saved unless
/// somebody says they bought it.
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../data/api/ai_gateway.dart';
import '../../data/api/scan_dto.dart';
import '../../data/api/shop_dto.dart';
import '../../data/capture/image_capture_source.dart';
import '../scan/garment_intake.dart';
import '../scan/scan_controller.dart' show ScanShot;

sealed class BuyState {
  const BuyState();
}

final class BuyIdle extends BuyState {
  const BuyIdle();
}

final class BuyReading extends BuyState {
  const BuyReading({required this.fromLink});

  final bool fromLink;
}

final class BuyFailed extends BuyState {
  const BuyFailed(this.message);

  final String message;
}

final class BuyConsidering extends BuyState {
  const BuyConsidering({
    required this.draft,
    this.shots = const [],
    this.guessed = false,
    this.saving = false,
  });

  final WardrobeItem draft;
  final List<ScanShot> shots;

  /// Read from the words in a link and nothing else.
  final bool guessed;
  final bool saving;

  BuyConsidering copyWith({WardrobeItem? draft, bool? saving}) =>
      BuyConsidering(
        draft: draft ?? this.draft,
        shots: shots,
        guessed: guessed,
        saving: saving ?? this.saving,
      );
}

class BuyController extends StateNotifier<BuyState> {
  BuyController(this._ref) : super(const BuyIdle());

  final Ref _ref;

  void reset() => state = const BuyIdle();

  Future<void> photograph({bool fromGallery = false}) async {
    final List<ScanImage> images;
    try {
      final camera = _ref.read(imageCaptureProvider);
      images = fromGallery
          ? await camera.pickMultiple()
          : [?await camera.capture()];
    } on CaptureFailure catch (failure) {
      return _fail(failure.message);
    } on Exception catch (error) {
      return _fail('The camera could not be opened. $error');
    }
    // Backed out, which is not an error.
    if (images.isEmpty || !mounted) return;

    state = const BuyReading(fromLink: false);
    final shots = [
      for (final (index, image) in images.indexed)
        ScanShot(
          image: image,
          role: switch (index) {
            0 => PhotoRole.front,
            1 => PhotoRole.back,
            _ => PhotoRole.detail,
          },
        ),
    ];
    try {
      final read = await _ref.read(garmentIntakeProvider).read(shots);
      if (!mounted) return;
      state = BuyConsidering(draft: read.draft, shots: shots);
    } on IntakeFailure catch (failure) {
      _fail(failure.message);
    }
  }

  Future<void> readLink(String text) async {
    final link = shopLinkIn(text);
    if (link == null) {
      return _fail(
        'That is not a web link. Copy it from the shop, starting with '
        'https://.',
      );
    }

    state = const BuyReading(fromLink: true);
    final reading = await _page(link);
    if (!mounted) return;
    if (reading != null) {
      final draft = _ref.read(garmentIntakeProvider).draftFrom(reading.garment);
      state = BuyConsidering(
        draft: draft.copyWith(
          name: reading.name,
          purchase: switch ((reading.price, reading.currency)) {
            (final double price, final String currency) => PurchaseInfo(
              priceMinorUnits: (price * 100).round(),
              currencyCode: currency,
              retailer: link.host.replaceFirst('www.', ''),
            ),
            _ => null,
          },
        ),
      );
      return;
    }

    final words = readLinkWords(link);
    final type = words.type;
    if (type == null) {
      return _fail(
        "That shop's page could not be read, and the link does not say what "
        'it is. Take a screenshot of it and choose that instead.',
      );
    }
    state = BuyConsidering(
      guessed: true,
      draft: _ref
          .read(garmentIntakeProvider)
          .draftFrom(
            GarmentScanResult(
              type: _guess(type),
              colors: _guess(ColorPalette([?words.color?.swatch])),
              composition: words.fiber == null
                  ? null
                  : _guess(FabricComposition({words.fiber!: 100})),
              suggestedName: words.name,
            ),
          ),
    );
  }

  static Confident<T> _guess<T extends Object>(T value) =>
      Confident(value, confidence: 0.5, source: Provenance.aiInference);

  /// Null for every way it can fail, an older server included.
  Future<ShopReading?> _page(Uri link) async {
    try {
      return await _ref.read(aiGatewayProvider).readShopPage(link);
    } on ScanFailure {
      return null;
    } on ScanContractError {
      return null;
    } on FormatException {
      return null;
    } on TypeError {
      return null;
    }
  }

  void setType(ItemType type) => _revise(
    (draft) => draft.copyWith(
      type: Confident.fromUser(type),
      // A name that was only the old type would now be wrong.
      name: draft.name == draft.type.value.label ? type.label : null,
    ),
  );

  void setColor(ColorFamily family) => _revise(
    (draft) => draft.copyWith(
      colors: Confident.fromUser(ColorPalette([family.swatch])),
    ),
  );

  void _revise(WardrobeItem Function(WardrobeItem draft) change) {
    if (state case final BuyConsidering now) {
      state = now.copyWith(
        draft: _ref
            .read(garmentIntakeProvider)
            .reresolveCare(change(now.draft)),
      );
    }
  }

  /// Saves it as a garment that is owned. Null when it could not be.
  Future<WardrobeItem?> bought() async {
    final now = state;
    if (now is! BuyConsidering || now.saving) return null;
    state = now.copyWith(saving: true);
    try {
      return await _ref
          .read(garmentIntakeProvider)
          .commit(now.draft, now.shots);
    } on Exception {
      if (mounted) state = now;
      return null;
    }
  }

  void _fail(String message) {
    if (mounted) state = BuyFailed(message);
  }
}

final buyControllerProvider =
    StateNotifierProvider.autoDispose<BuyController, BuyState>(
      BuyController.new,
    );

/// The answer about the garment being considered, kept up with the wardrobe.
final purchaseCheckProvider = Provider.autoDispose<PurchaseCheck?>((ref) {
  final state = ref.watch(buyControllerProvider);
  final owned = ref.watch(ownedItemsProvider).valueOrNull;
  if (state is! BuyConsidering || owned == null) return null;
  return checkPurchase(state.draft, wardrobe: owned);
});
