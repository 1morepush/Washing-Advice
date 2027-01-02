/// Getting a listing onto Depop as quickly as copying allows.
///
/// Depop takes listings only from its own app and from invited partners, so
/// nothing here posts anything. What it does is take the slow part out of the
/// copying: the photographs go to the phone's photo library in one tap, in the
/// listing's order, and every box of Depop's form is laid out here in the
/// order Depop asks, each with its own copy button when it is typed and the
/// exact choice to make when it is picked. The rules for what goes in each box
/// are the core's ([depopFormFields]); this is the screen around them.
///
/// **Finishing goes back through the editor.** The editor beneath holds a
/// working copy of the listing and stores it as it is typed, so a status
/// changed here behind its back would be written over by its next save. When
/// the editor is underneath, "I've posted it" answers it with true and the
/// editor marks the listing as listed through its own session. Opened on its
/// own, from a link, there is no editor to overwrite anything, and it is
/// marked here.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../../core/providers.dart';
import '../../../core/theme.dart';
import '../../../data/photos/photo_handover_port.dart';
import '../../../widgets/device_word.dart';
import '../../../widgets/notice.dart';
import '../../../widgets/rinse_kit.dart';
import '../../../widgets/state_view.dart';
import '../../../widgets/stored_image.dart';
import '../editor/fields.dart';
import '../editor/photo_views.dart' show PhotoSilhouette;
import '../editor/price_links.dart' show openLink;
import '../listing_controller.dart';
import '../../../widgets/wide_layout.dart';

/// Where Open Depop goes. Depop's own sell page is not a public address, so
/// this is its home page, which an iPhone with the Depop app opens in the app;
/// Sell is one tap from there.
final Uri depopHome = Uri.parse('https://www.depop.com/');

/// The address of the screen for listing [id].
String postOnDepopRoute(ListingId id) => '/listing/${id.value}/post';

class PostOnDepopScreen extends ConsumerWidget {
  const PostOnDepopScreen({required this.id, super.key});

  final ListingId id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stored = ref.watch(listingProvider(id));
    final editor = '/listing/${id.value}';

    return Scaffold(
      appBar: ReadableAppBar(
        width: twoPaneWidth,
        leading: Navigator.of(context).canPop()
            ? null
            : BackButton(onPressed: () => context.go(editor)),
        title: const AppBarTitle('Post on Depop'),
      ),
      body: stored.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyView(
          icon: Icons.error_outline,
          title: 'Could not open this listing',
          message:
              'Something went wrong reading your listings. They are still on '
              'this $deviceWord — go back and try again.',
        ),
        data: (listing) => listing == null
            ? EmptyView(
                icon: Icons.search_off_outlined,
                title: 'This listing no longer exists',
                message: 'It may have been deleted.',
                action: FilledButton(
                  onPressed: () => context.go('/sell'),
                  child: const Text('Back to Sell'),
                ),
              )
            : _PostSteps(listing: listing),
      ),
    );
  }
}

class _PostSteps extends ConsumerStatefulWidget {
  const _PostSteps({required this.listing});

  final Listing listing;

  @override
  ConsumerState<_PostSteps> createState() => _PostStepsState();
}

class _PostStepsState extends ConsumerState<_PostSteps> {
  /// The fields copied so far, ticked so the person can see where they are
  /// after switching back from Depop.
  final Set<String> _copied = {};

  /// The photographs, read ahead of the tap that saves them: a browser opens
  /// its share sheet only while that tap is fresh, and reading them after it
  /// would spend that.
  List<HandedPhoto>? _photos;
  List<String> _photoUris = const [];
  bool _photosSaved = false;
  bool _saving = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _startReading();
  }

  @override
  void didUpdateWidget(_PostSteps oldWidget) {
    super.didUpdateWidget(oldWidget);
    final uris = [for (final photo in widget.listing.photos) photo.uri];
    if (!_sameUris(uris, _photoUris)) {
      // Different photographs: what was saved before is not these.
      _photosSaved = false;
      _startReading();
    }
  }

  /// Starts reading the photographs. Called before a build, from [initState]
  /// and [didUpdateWidget], so the "getting ready" state needs no setState:
  /// the build that follows shows it.
  void _startReading() {
    _photos = null;
    unawaited(_readPhotos());
  }

  static bool _sameUris(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<void> _readPhotos() async {
    final photos = widget.listing.photos;
    _photoUris = [for (final photo in photos) photo.uri];
    final asked = _photoUris;

    final store = ref.read(imageStoreProvider);
    final read = <HandedPhoto>[];
    for (final (index, photo) in photos.indexed) {
      Uint8List? bytes;
      try {
        bytes = await store.read(photo.uri);
      } on Exception {
        bytes = null;
      }
      if (bytes == null || bytes.isEmpty) continue;
      final type = imageMimeType(bytes);
      final number = (index + 1).toString().padLeft(2, '0');
      read.add(
        HandedPhoto(
          name: 'depop-$number-${photo.shot.name}.${imageExtension(type)}',
          bytes: bytes,
          mimeType: type,
        ),
      );
    }
    // A newer read started while this one was going: it is the one to keep.
    if (!mounted || !identical(asked, _photoUris)) return;
    setState(() => _photos = read);
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _savePhotos(List<HandedPhoto> photos) async {
    setState(() => _saving = true);
    final result = await ref.read(photoHandoverProvider).hand(photos);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (result == PhotoHandoverResult.done) _photosSaved = true;
    });
    if (result == PhotoHandoverResult.failed) {
      _say("The photos couldn't be saved. Try again.");
    }
  }

  Future<void> _copy(DepopFormField field) async {
    final text = field.copyText;
    if (text == null) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    setState(() => _copied.add(field.key));
    _say('${field.label} copied — paste it into Depop');
  }

  Future<void> _posted() async {
    final listing = widget.listing;
    if (Navigator.of(context).canPop()) {
      // The editor beneath records it through its own working copy.
      context.pop(true);
      return;
    }
    setState(() => _finishing = true);
    try {
      await ref.read(listingControllerProvider).markListed(listing);
      if (!mounted) return;
      context.go('/listing/${listing.id.value}');
    } on Exception {
      if (!mounted) return;
      setState(() => _finishing = false);
      _say("It couldn't be marked as listed. Try again.");
    }
  }

  @override
  Widget build(BuildContext context) {
    final listing = widget.listing;
    final fields = depopFormFields(listing);
    final gaps = [
      // Depop's category picker starts with Men or Women, so a category that
      // reads the same for both still leaves that choice to make.
      if (listing.department == null) 'Men or Women',
      for (final field in fields)
        if (!field.hasValue && _required.contains(field.key)) field.label,
    ];

    return SafeArea(
      top: false,
      child: ReadableList(
        width: twoPaneWidth,
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: CappedWidth(
              width: 560,
              child: QuietText(
                "Depop doesn't take listings from other apps, so this sets out "
                'everything in the order its form asks for it, ready to copy.',
              ),
            ),
          ),
          if (gaps.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Notice(
                icon: Icons.edit_note_outlined,
                warning: true,
                text:
                    'Still missing: ${gaps.join(', ')}. Depop asks for '
                    '${gaps.length == 1 ? 'it' : 'them'}, so add '
                    '${gaps.length == 1 ? 'it' : 'them'} in the listing first.',
              ),
            ),
          CardColumns(
            gap: 0,
            columnGap: -16,
            maxColumns: 2,
            // The form is the long one; what comes before it goes beside it.
            columnOf: (index, _) => index < 2 ? 0 : 1,
            children: [
              _PhotosStep(
                listing: listing,
                photos: _photos,
                saved: _photosSaved,
                saving: _saving,
                sharesToPhotos: ref.read(photoHandoverProvider).sharesToPhotos,
                onSave: _savePhotos,
              ),
              EditorSection(
                title: '2. Open Depop',
                intro:
                    'Tap Sell, add the photos you saved, then come back here for '
                    'each box.',
                children: [
                  ButtonGroup(
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('open-depop'),
                        onPressed: () => openLink(context, ref, depopHome),
                        icon: const Icon(Icons.open_in_new),
                        label: const Text('Open Depop'),
                      ),
                    ],
                  ),
                ],
              ),
              EditorSection(
                title: '3. Fill in the form',
                intro: 'Top to bottom, as Depop asks.',
                children: [
                  for (final (index, field) in fields.indexed) ...[
                    if (index > 0) const Divider(height: 32),
                    _FieldRow(
                      field: field,
                      copied: _copied.contains(field.key),
                      onCopy: () => _copy(field),
                    ),
                  ],
                ],
              ),
              EditorSection(
                title: '4. Post it',
                children: listing.status == ListingStatus.draft
                    ? [
                        const QuietText(
                          'Once it is up on Depop, say so, and the app starts '
                          'counting how long it has been listed.',
                        ),
                        const SizedBox(height: 12),
                        ButtonGroup(
                          children: [
                            FilledButton(
                              key: const ValueKey('posted'),
                              onPressed: _finishing ? null : _posted,
                              child: const Text("I've posted it"),
                            ),
                          ],
                        ),
                      ]
                    : const [
                        QuietText('This listing is already marked as posted.'),
                      ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The boxes Depop will not post without, which the warning at the top names
/// when the listing has nothing for them.
const Set<String> _required = {'description', 'category', 'condition', 'price'};

/// Step one: the photographs, numbered in the order Depop should get them.
class _PhotosStep extends StatelessWidget {
  const _PhotosStep({
    required this.listing,
    required this.photos,
    required this.saved,
    required this.saving,
    required this.sharesToPhotos,
    required this.onSave,
  });

  final Listing listing;

  /// Read and ready to hand over; null while they are being read.
  final List<HandedPhoto>? photos;
  final bool saved;
  final bool saving;
  final bool sharesToPhotos;
  final void Function(List<HandedPhoto>) onSave;

  @override
  Widget build(BuildContext context) {
    final count = listing.photos.length;
    if (count == 0) {
      return const EditorSection(
        title: '1. Photos',
        children: [
          QuietText(
            'No photos on this listing yet. Add them in the listing first: '
            'Depop needs at least one.',
          ),
        ],
      );
    }

    final ready = photos;
    final noun = count == 1 ? 'photo' : '$count photos';
    final action = sharesToPhotos ? 'Save $noun to Photos' : 'Download $noun';

    return EditorSection(
      title: '1. Photos',
      intro: sharesToPhotos
          ? 'In the share sheet, tap Save Images. In Depop, pick them in this '
                'order: the first is the cover.'
          : 'They download as files. In Depop, add them in this order: the '
                'first is the cover.',
      children: [
        SizedBox(
          height: 76,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: count,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) => _NumberedPhoto(
              number: index + 1,
              photo: listing.photos[index],
              type: listing.itemType,
            ),
          ),
        ),
        const SizedBox(height: 12),
        ButtonGroup(
          children: [
            FilledButton.icon(
              key: const ValueKey('save-photos'),
              onPressed: ready == null || ready.isEmpty || saving
                  ? null
                  : () => onSave(ready),
              icon: Icon(saved ? Icons.check : Icons.download_outlined),
              label: Text(
                ready == null
                    ? 'Getting the photos ready…'
                    : saved
                    ? '$action again'
                    : action,
              ),
            ),
          ],
        ),
        if (ready != null && ready.length < count) ...[
          const SizedBox(height: 8),
          QuietText(
            ready.isEmpty
                ? "These photos couldn't be read from this $deviceWord."
                : "${count - ready.length} of the photos couldn't be read, "
                      'so the rest are saved.',
          ),
        ],
      ],
    );
  }
}

class _NumberedPhoto extends StatelessWidget {
  const _NumberedPhoto({
    required this.number,
    required this.photo,
    required this.type,
  });

  final int number;
  final ListingPhoto photo;
  final ItemType type;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: context.rinse.tileBorderRadius,
      child: SizedBox(
        width: 76,
        height: 76,
        child: Stack(
          fit: StackFit.expand,
          children: [
            StoredImage(
              uri: photo.uri,
              fallback: PhotoSilhouette(type: type),
              semanticLabel: 'Photo $number, ${photo.shot.label}',
            ),
            PositionedDirectional(
              top: 4,
              start: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(
                  color: scheme.inverseSurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '$number',
                  style: TextStyle(
                    color: scheme.onInverseSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One of Depop's boxes: its name, what goes in it, and a copy button when it
/// is typed.
class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.field,
    required this.copied,
    required this.onCopy,
  });

  final DepopFormField field;
  final bool copied;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = field.value;
    final long = field.key == 'description';
    final canCopy = field.copyText != null;

    final shown = value == null
        ? Notice(
            icon: Icons.info_outline,
            warning: true,
            text: field.missing ?? 'Nothing for this yet.',
          )
        : long
        ? InsetPanel(
            child: SelectableText(value, style: theme.textTheme.bodyMedium),
          )
        : SelectableText(
            value,
            style: theme.textTheme.bodyLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          );

    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: SubHeading(field.label)),
              if (copied)
                Icon(
                  Icons.check_circle,
                  size: 20,
                  color: theme.colorScheme.primary,
                  semanticLabel: 'Copied',
                ),
            ],
          ),
          const SizedBox(height: 6),
          shown,
          if (field.note case final note? when value != null) ...[
            const SizedBox(height: 4),
            QuietText(note),
          ],
          if (value != null && field.entry == DepopEntry.picked) ...[
            const SizedBox(height: 4),
            const QuietText("Choose this from Depop's list."),
          ],
          if (canCopy) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: long
                  ? ButtonGroup(
                      children: [
                        FilledButton.tonalIcon(
                          key: ValueKey('copy-${field.key}'),
                          onPressed: onCopy,
                          icon: const Icon(Icons.copy_outlined),
                          label: const Text('Copy description'),
                        ),
                      ],
                    )
                  : FilledButton.tonalIcon(
                      key: ValueKey('copy-${field.key}'),
                      onPressed: onCopy,
                      icon: const Icon(Icons.copy_outlined),
                      label: Text('Copy ${field.label.toLowerCase()}'),
                    ),
            ),
          ],
        ],
      ),
    );
  }
}
