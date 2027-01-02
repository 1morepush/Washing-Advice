/// The body of the item page: facts, care, and what can be done next.
///
/// Split from the screen, which keeps the app bar, the menu and deleting.
library;

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../widgets/care_symbol.dart';
import '../../widgets/confidence_chip.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/motion.dart';
import '../../widgets/photo_viewer.dart';
import '../../widgets/rinse_kit.dart';
import '../history/wear_log.dart';
import '../laundry/wash_after_sheet.dart';
import '../laundry/laundry_controller.dart';
import 'care_text.dart';
import '../../data/images/image_store.dart';
import 'cutout_controller.dart';
import 'redo_cutouts_controller.dart';
import 'own_care_sheet.dart';
import '../history/undo.dart';

/// Whether the garment page has room for its picture beside the details: a
/// desktop window, or a tablet on its side. Under it they are stacked.
bool itemPageIsWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= 840;

/// The most the wide page spreads, shared with the bar above it.
const double itemPageWidth = 1500;

class ItemDetails extends StatefulWidget {
  const ItemDetails({required this.item, super.key});

  final WardrobeItem item;

  @override
  State<ItemDetails> createState() => _ItemDetailsState();
}

class _ItemDetailsState extends State<ItemDetails> {
  /// The details' scrolling in the wide page, so the picture can pass the
  /// mouse wheel on to it.
  final ScrollController _details = ScrollController();

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      itemPageIsWide(context) ? _wide(context) : _stacked(context);

  /// The garment across the top, as wide as the screen and up to about half of
  /// its height: large, with the name and what to do about it still in view.
  Widget _stacked(BuildContext context) {
    final window = MediaQuery.sizeOf(context);
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        // Full-bleed so it joins the AppBar seamlessly; the details below stay
        // at a comfortable reading width on tablets.
        ColoredBox(
          color: context.rinse.garmentTile,
          child: SizedBox(
            height: math.max(
              216,
              math.min(window.width * 0.9, window.height * 0.46),
            ),
            child: _Hero(item: widget.item),
          ),
        ),
        ReadableBody(child: _Facts(item: widget.item)),
      ],
    );
  }

  /// The garment in a column of its own that stays put while the details
  /// scroll beside it.
  Widget _wide(BuildContext context) => SafeArea(
    top: false,
    bottom: false,
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: itemPageWidth),
        child: LayoutBuilder(
          builder: (context, page) {
            // A little over half to the picture, and no more to the details
            // than is comfortable to read.
            final details = math.min(page.maxWidth * 0.46, 660.0);
            final picture = page.maxWidth - details - 16;
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 0, 16),
                  child: Listener(
                    onPointerSignal: _scrollDetails,
                    child: ClipRRect(
                      borderRadius: context.rinse.tileBorderRadius,
                      child: ColoredBox(
                        color: context.rinse.garmentTile,
                        child: SizedBox(
                          width: picture,
                          // No taller than a garment that wide needs.
                          height: math.min(
                            math.max(0, page.maxHeight - 16),
                            picture * 1.2,
                          ),
                          child: _Hero(item: widget.item),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView(
                    controller: _details,
                    padding: const EdgeInsets.only(bottom: 32),
                    children: [_Facts(item: widget.item)],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  /// The picture is half the window, and a wheel that did nothing over it
  /// would feel broken.
  void _scrollDetails(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || !_details.hasClients) return;
    GestureBinding.instance.pointerSignalResolver.register(
      event,
      (_) => _details.position.pointerScroll(event.scrollDelta.dy),
    );
  }
}

/// Everything about the garment but its picture, from its name down.
class _Facts extends StatelessWidget {
  const _Facts({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context) {
    final care = item.effectiveCare;
    final allSymbols = careSymbolsFor(care);
    List<CareSymbolKind> symbols(CareSymbolGroup group) => [
      for (final kind in allSymbols)
        if (kind.group == group) kind,
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _NameHeading(item: item),
        _Actions(item: item),
        if (CutoutController.isAvailableFor(item))
          _CutoutPrompt(
            id: item.id,
            hasCutout: item.photos.displayPhoto?.hasCutout ?? false,
            handEdited: isHandEditedCutout(item.photos.displayPhoto?.cutoutUri),
            canCutAgain:
                RedoCutoutsController.skipReason(item) != RedoSkip.worn,
          ),
        if (item.needsCareTagScan) _ScanPrompt(item: item),
        _Section(
          title: 'What it is',
          children: [
            _Fact(
              label: 'Type',
              value: item.type.value.label,
              belief: item.type,
            ),
            if (item.brand case final Confident<String> brand)
              _Fact(label: 'Brand', value: brand.value, belief: brand),
            if (item.countryOfOrigin case final Confident<String> made)
              _Fact(label: 'Made in', value: made.value, belief: made),
            _Fact(
              label: 'Fabric',
              value: item.composition.value.label,
              belief: item.composition,
            ),
            _Fact(
              label: 'Color',
              value: item.colors.value.colors
                  .map((c) => c.name ?? c.hex)
                  .join(', '),
              belief: item.colors,
              // Colour is the one missing fact that changes what the app
              // *does* rather than only what it displays: with no palette
              // the garment sorts by a default, and the load it lands in
              // is a guess. Worth one tap to fix, from the screen where
              // the gap is visible.
              action: item.colors.value.colors.isEmpty
                  ? TextButton(
                      onPressed: () =>
                          context.push('/item/${item.id.value}/edit'),
                      child: const Text('Set it'),
                    )
                  : null,
            ),
            if (item.sizeLabel case final String size)
              _Fact(label: 'Size', value: size),
          ],
        ),
        _Section(
          // Named for the decision it drives, not for the data it shows.
          title: 'How to wash it',
          trailing: ConfidenceChip(
            confidence: item.care.confidence,
            source: item.care.source,
          ),
          children: [
            // One row for each instruction, the label's symbol beside the
            // words and never instead of them: an instruction with no
            // exact symbol (a 20° wash) is still spelled out.
            _CareFact(
              label: 'Wash',
              value: washSummary(care.wash),
              symbols: symbols(CareSymbolGroup.wash),
            ),
            _CareFact(
              label: 'Dry',
              value: drySummary(care.dry),
              symbols: symbols(CareSymbolGroup.dry),
            ),
            _CareFact(
              label: 'Iron',
              value: ironSummary(care.iron),
              symbols: symbols(CareSymbolGroup.iron),
            ),
            _CareFact(
              label: 'Bleach',
              value: care.bleach.label,
              symbols: symbols(CareSymbolGroup.bleach),
            ),
            // Shown only when the label actually said something. A
            // garment whose label is silent about dry cleaning would
            // otherwise grow a row asserting a permission nobody gave.
            // The label comes from `careFieldLabel` so this row and the
            // review screen's diff cannot drift into two words for one
            // thing.
            if (dryCleanSummary(care) case final String line)
              _CareFact(
                label: careFieldLabel('professional.doNotDryClean'),
                value: line,
                symbols: symbols(CareSymbolGroup.professional),
              ),
            if (care.warnings.isNotEmpty)
              _CareFact(
                label: 'Take care',
                value: care.warnings.map((w) => w.label).join(', '),
                symbols: const [],
              ),
          ],
        ),
        _Section(
          title: 'Laundry',
          children: [
            // An empty palette still produces a colour class, because
            // `ColorClass` has a default and the sorter must put the
            // garment somewhere. Said plainly rather than shown as a
            // decision: it lands in darks because that is the harmless
            // mistake, not because anything looked at the garment.
            _Fact(
              label: 'Sorts into',
              value: item.colors.value.colors.isEmpty
                  ? '${item.colorClass.label} — assumed, no color recorded'
                  : item.colorClass.label,
            ),
            _Fact(label: 'Fabric weight', value: item.fabricClass.label),
            if (item.isLikelyToBleed)
              const _Fact(
                label: 'Dye',
                // The condition is `isLikelyToBleed`, which is already
                // restricted to items washed fewer than three times, so
                // the explanation can state the reason rather than the
                // rule.
                value: 'Still new enough to run — wash separately',
              ),
            if (item.producesLint)
              const _Fact(label: 'Lint', value: 'Sheds onto other fabrics'),
            if (item.attractsLint)
              const _Fact(label: 'Lint', value: 'Shows other fabrics\' lint'),
          ],
        ),
        _Section(
          title: 'Use',
          trailing: _WoreItButton(id: item.id),
          children: [
            _Fact(label: 'Worn', value: '${item.usage.timesWorn} times'),
            _Fact(label: 'Washed', value: '${item.usage.timesWashed} times'),
            _Fact(
              label: 'Goes in the wash',
              value: washAfterStatus(item),
              action: TextButton(
                onPressed: () => changeWashAfter(context, item),
                child: const Text('Change'),
              ),
            ),
            if (item.costPerWear case final double cost)
              // With the currency it was recorded in. A bare "4.99" is
              // not a number anyone can act on, and assuming the user's
              // local currency would silently misstate what they paid.
              _Fact(
                label: 'Cost per wear',
                value: formatMoney(cost, item.purchase?.currencyCode ?? ''),
              ),
            _Fact(label: 'Status', value: item.lifecycle.label),
          ],
        ),
        if (item.notes case final String notes)
          _Section(
            title: 'Notes',
            children: [_Fact(label: '', value: notes)],
          ),
      ],
    );
  }
}

/// Records a wear.
///
/// On the detail screen rather than the list, because it is a deliberate act
/// and a stray tap in a scrolling list would quietly corrupt the counters that
/// cost-per-wear and "never worn" are computed from.
class _WoreItButton extends ConsumerStatefulWidget {
  const _WoreItButton({required this.id});

  final ItemId id;

  @override
  ConsumerState<_WoreItButton> createState() => _WoreItButtonState();
}

class _WoreItButtonState extends ConsumerState<_WoreItButton> {
  bool _saving = false;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    onPressed: _saving
        ? null
        : () async {
            setState(() => _saving = true);
            final messenger = ScaffoldMessenger.of(context);
            try {
              await wearWithUndo(
                context,
                ids: [widget.id],
                action: () => ref.read(wearLogProvider).log([widget.id]),
              );
            } on Object catch (error) {
              messenger.showSnackBar(
                SnackBar(content: Text('That could not be saved. $error')),
              );
            } finally {
              if (mounted) setState(() => _saving = false);
            }
          },
    icon: const Icon(Icons.add, size: 18),
    label: const Text('Wore it'),
  );
}

/// The banner asking for a care label scan.
///
/// Shown only when [WardrobeItem.needsCareTagScan] — that is, when the belief
/// is weak enough that acting on it risks damage. Prompting on every item would
/// make the prompt meaningless.
class _ScanPrompt extends ConsumerWidget {
  const _ScanPrompt({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: context.rinse.tileBorderRadius,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.document_scanner_outlined,
                color: scheme.onTertiaryContainer,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'These instructions are a guess. Scan the care label to be '
                  'sure.',
                  style: TextStyle(color: scheme.onTertiaryContainer),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          // Scanning is still the better answer where a label exists, so it
          // keeps the emphasis. Telling the app is the way out for the case
          // scanning cannot reach — worn away, cut out, never sewn in — which
          // this prompt used to have no answer for at all.
          //
          // In the warning's own colours: the default tonal blue all but
          // disappeared into the amber (about 1.1:1).
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: scheme.onTertiaryContainer,
                ),
                onPressed: () async {
                  final stated = await showOwnCareSheet(context, item: item);
                  if (stated == null) return;
                  await ref
                      .read(wardrobeRecorderProvider)
                      .setOwnCare(item: item, care: stated);
                  ref.invalidate(itemProvider(item.id));
                },
                child: const Text('No label? Tell it'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.onTertiaryContainer,
                  foregroundColor: scheme.tertiaryContainer,
                ),
                onPressed: () =>
                    context.push('/item/${item.id.value}/care-label'),
                child: const Text('Scan the label'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Offers to remove the background of an item that still has one.
///
/// Shown only where it can do something: an item with a photograph and no
/// cutout. Items scanned since the feature arrived already have one and never
/// see this.
/// The things you actually came here to do, in words.
///
/// In the body rather than the app bar because that bar was carrying five
/// unlabelled icons and had squeezed the garment's name to "Charco…". An icon
/// is fine for an action people already know is there; it is useless for
/// introducing one, and "ask about a spill" is not a thing anyone goes looking
/// for behind a scrubbing brush.
///
/// A `Wrap`, so a large text scale drops them onto their own lines rather than
/// running off a narrow phone.
class _Actions extends ConsumerWidget {
  const _Actions({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Wrap(
      spacing: 8,
      children: [
        // The one-garment way into the basket. A whole load is what the
        // laundry screen is for; the common case is taking one thing off.
        if (item.lifecycle == LifecycleState.active)
          FilledButton.tonalIcon(
            onPressed: () async {
              await withUndo(
                context,
                ids: [item.id],
                action: () => ref.read(laundryControllerProvider).move([
                  item.id,
                ], LifecycleState.inLaundry),
                message: () => '${item.displayName} is in the basket.',
              );
              if (context.mounted) context.go('/laundry');
            },
            icon: const Icon(Icons.local_laundry_service_outlined),
            label: const Text('Put in the wash'),
          )
        else if (item.lifecycle.isInLaundryCycle)
          FilledButton.tonalIcon(
            onPressed: () => context.go('/laundry'),
            icon: const Icon(Icons.local_laundry_service),
            label: Text(item.lifecycle.label),
          ),
        TextButton.icon(
          onPressed: () => context.push('/item/${item.id.value}/stain'),
          icon: const Icon(Icons.cleaning_services_outlined),
          label: const Text('Spilled something?'),
        ),
      ],
    ),
  );
}

class _CutoutPrompt extends ConsumerWidget {
  const _CutoutPrompt({
    required this.id,
    required this.hasCutout,
    required this.handEdited,
    required this.canCutAgain,
  });

  final ItemId id;

  /// Whether there is already a mask, which changes this from an offer into a
  /// second chance. Both are worth having: a cutout the remover got wrong
  /// outranks the untouched photograph everywhere, so "it looks wrong" needs
  /// somewhere to go.
  final bool hasCutout;

  /// Whether that mask is somebody's own work, which is asked about before it
  /// is replaced.
  final bool handEdited;

  /// False for a garment added from a photo of somebody wearing it: its
  /// outline came from that scan, and the lay-flat remover would guess worse.
  final bool canCutAgain;

  Future<void> _cutAgain(BuildContext context, WidgetRef ref) async {
    if (handEdited) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Replace your edited cutout?'),
          content: const Text(
            'You tidied this cutout by hand. Cutting it out again starts from '
            'the photo and your changes are lost.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('Keep mine'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (sure != true) return;
    }
    await ref.read(cutoutControllerProvider(id).notifier).generate();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(cutoutControllerProvider(id));
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            switch (status) {
              CutoutStatus.working => 'Removing the background…',
              CutoutStatus.failed =>
                'The garment could not be told apart from its background. '
                    'You can still mark it out by hand.',
              CutoutStatus.done => 'Cut out again from the photo.',
              _ when hasCutout && canCutAgain =>
                'Ragged edges, or background left in? Cut it out again, or '
                    'tidy it by hand.',
              _ when hasCutout =>
                'If the background removal took part of the garment with it, '
                    'tidy it by hand.',
              _ => 'Remove the background to make this easier to spot.',
            },
            style: theme.textTheme.bodySmall?.copyWith(
              color: status == CutoutStatus.failed
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
            ),
          ),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (status == CutoutStatus.working)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              else ...[
                // Offered for a garment that has a cutout too. The remover
                // gives one photograph the same answer every time, but it is
                // not the remover it was: a cutout from an older version is
                // worth making again. Gone once this version has had its go.
                if (!hasCutout || (canCutAgain && status != CutoutStatus.done))
                  TextButton(
                    onPressed: () => _cutAgain(context, ref),
                    child: Text(
                      status == CutoutStatus.failed
                          ? 'Try again'
                          : hasCutout
                          ? 'Cut out again'
                          : 'Clean up',
                    ),
                  ),
                TextButton(
                  onPressed: () => context.push('/item/${id.value}/mask'),
                  child: Text(hasCutout ? 'Tidy by hand' : 'Mark out by hand'),
                ),
                // The last resort, and sometimes the only one that works: no
                // mask rescues a garment photographed against a wall its own
                // colour, with a hand and a shadow in shot. A different
                // photograph is the only thing that changes the answer.
                TextButton(
                  onPressed: () => context.push('/item/${id.value}/retake'),
                  child: const Text('New photo'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children, this.trailing});

  final String title;
  final List<Widget> children;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // A `Wrap`, for the same reason `_Fact` uses one: the trailing
          // widget is a confidence chip whose text runs to "Confident · from
          // the care label", and unflexed beside a heading it overflowed once
          // the system text size went up. Here it drops below the heading
          // instead.
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (trailing case final Widget trailing) trailing,
            ],
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    ),
  );
}

/// The garment as large as the space it is given, on a tile the page draws.
///
/// All of the tile opens the viewer, and a mark in the corner says so: a
/// picture that only turned out to be a button once it was pressed was one
/// nobody pressed.
class _Hero extends StatelessWidget {
  const _Hero({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context) =>
      // Already on the garment's page, so the viewer has no "Open garment".
      EnlargeOnTap(
        item: item,
        offerOpen: false,
        borderRadius: itemPageIsWide(context) ? null : BorderRadius.zero,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Padding(
              padding: const EdgeInsets.all(10),
              child: GarmentHero(
                id: item.id,
                // No backdrop, because the page has drawn the tile.
                child: ItemThumbnail(
                  item: item,
                  size: double.infinity,
                  backdrop: false,
                  trimmed: true,
                ),
              ),
            ),
            Positioned(
              right: 12,
              bottom: 12,
              child: _EnlargeMark(photos: item.photos.photos.length),
            ),
          ],
        ),
      );
}

/// "This opens", and how many photographs there are when it is several.
///
/// In words where there is room for them beside the garment. Not a tooltip,
/// which a phone never shows and which sat in the middle of the garment.
class _EnlargeMark extends StatelessWidget {
  const _EnlargeMark({required this.photos});

  final int photos;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final words = switch ((itemPageIsWide(context), photos > 1)) {
      (true, true) => 'See all $photos photos',
      (true, false) => 'See it full screen',
      (false, true) => '$photos photos',
      (false, false) => null,
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.open_in_full, size: 18, color: scheme.onSurface),
            if (words != null) ...[
              const SizedBox(width: 6),
              Text(
                words,
                style: Theme.of(
                  context,
                ).textTheme.labelMedium?.copyWith(color: scheme.onSurface),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// One care instruction: the label's symbols, then what they mean.
///
/// The symbols are hidden from a screen reader because the words beside them
/// say the same thing, and say it exactly.
class _CareFact extends StatelessWidget {
  const _CareFact({
    required this.label,
    required this.value,
    required this.symbols,
  });

  final String label;
  final String value;
  final List<CareSymbolKind> symbols;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          // Room for two, the most one row has (tumble drying and air drying),
          // so the words line up down the section.
          SizedBox(
            width: 76,
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final kind in symbols)
                  CareSymbol(
                    kind: kind,
                    color: theme.colorScheme.onSurface,
                    size: 32,
                    semanticLabel: '',
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A single labelled claim, with its provenance when it has one.
class _Fact extends StatelessWidget {
  const _Fact({
    required this.label,
    required this.value,
    this.belief,
    this.action,
  });

  final String label;
  final String value;

  /// The belief this fact came from, if it is an inference rather than
  /// something derived or entered.
  final Confident<Object>? belief;

  /// Something to do about this fact, shown after the value.
  ///
  /// For the rows where "not known" is worth fixing on the spot. Telling
  /// someone a fact is missing and leaving them to find the screen that sets
  /// it is half an answer.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // A `Wrap` rather than the value and the chip as two more children
    // of the row. A chip reading "Confident · from the care label" is
    // nearly 200dp wide, and unflexed beside a 110dp label column it
    // overflowed a 320dp phone outright — and a 393dp one as soon as
    // the system text size went up a notch, which is the case this
    // screen is most likely to be read in.
    //
    // The cost is that the chip now sits after the value rather than
    // flush right, so the chips down the screen no longer line up. That
    // is worth it: the alternative is content that cannot be seen at
    // all, and no flex arrangement can say "take your natural width if
    // it fits, shrink if it does not" without measuring the text.
    final valueWrap = Wrap(
      spacing: 8,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Never an empty string. A fact the app has nothing to say
        // about used to render as a label, a gap and a lone chip —
        // which reads as a broken screen rather than as missing
        // information, and was reported as one. Colour is the row that
        // hits it: a scan whose palette came back empty leaves an
        // "Unsure · assumed" chip floating beside nothing.
        Text(
          value.trim().isEmpty ? 'Not known' : value,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: value.trim().isEmpty ? null : FontWeight.w700,
            // Greyed and italic when there is nothing, so absence does
            // not read as a garment whose colour is called "Not known".
            color: value.trim().isEmpty
                ? theme.colorScheme.onSurfaceVariant
                : null,
            fontStyle: value.trim().isEmpty ? FontStyle.italic : null,
          ),
        ),
        // Only the doubtful ones. "Confident" on every line was a
        // column of badges to read past, and hid the one that
        // mattered; the edit page still says where each came from.
        if (belief case final Confident<Object> belief
            when ConfidenceThresholds.bandFor(belief.confidence) !=
                ConfidenceBand.high)
          ConfidenceChip.of(belief),
        ?action,
      ],
    );
    final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.3;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (label.isEmpty) return valueWrap;
          final stacked = largeText || constraints.maxWidth < 260;
          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                valueWrap,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 110,
                child: Text(
                  label,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Expanded(child: valueWrap),
            ],
          );
        },
      ),
    );
  }
}

/// The garment's name as the page's heading, with what it is underneath:
/// "Uniqlo · Sweater", built only from what is recorded, so a garment with no
/// brand reads just "Sweater".
class _NameHeading extends StatelessWidget {
  const _NameHeading({required this.item});

  final WardrobeItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = garmentSubtitle(item);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.displayName,
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: theme.textTheme.bodyLarge?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
