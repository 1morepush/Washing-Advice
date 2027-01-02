/// "Should I buy this?", in the shop or with a link from one.
library;

import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:wardrobe_core/wardrobe_core.dart';

import '../../core/theme.dart';
import '../../widgets/back_navigation.dart';
import '../../widgets/color_dot.dart';
import '../../widgets/item_thumbnail.dart';
import '../../widgets/motion.dart';
import '../../widgets/notice.dart';
import '../../widgets/rinse_kit.dart';
import '../../widgets/state_view.dart';
import 'buy_controller.dart';
import '../../widgets/wide_layout.dart';

class BuyScreen extends ConsumerWidget {
  const BuyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(buyControllerProvider);
    final check = ref.watch(purchaseCheckProvider);

    return Scaffold(
      appBar: ReadableAppBar(
        leading: backLeading(context, '/more'),
        title: const Text('Should I buy this?'),
        width: wideWidth,
      ),
      body: ContentSwitch(
        child: switch (state) {
          BuyIdle() => const _Ask(key: ValueKey('ask')),
          BuyFailed(:final message) => _Ask(
            key: const ValueKey('ask'),
            problem: message,
          ),
          BuyReading(:final fromLink) => LoadingView(
            key: const ValueKey('reading'),
            title: fromLink ? "Reading the shop's page" : 'Looking at it',
            detail: 'Then it is compared with what you own.',
          ),
          final BuyConsidering now =>
            check == null
                ? const Center(
                    key: ValueKey('loading'),
                    child: CircularProgressIndicator(),
                  )
                : _Answer(
                    key: const ValueKey('answer'),
                    state: now,
                    check: check,
                  ),
        },
      ),
    );
  }
}

class _Ask extends ConsumerStatefulWidget {
  const _Ask({this.problem, super.key});

  final String? problem;

  @override
  ConsumerState<_Ask> createState() => _AskState();
}

class _AskState extends ConsumerState<_Ask> {
  final _link = TextEditingController();

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  void _read() {
    if (_link.text.trim().isEmpty) return;
    ref.read(buyControllerProvider.notifier).readLink(_link.text);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final buy = ref.read(buyControllerProvider.notifier);
    return ReadableList(
      width: wideWidth,
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        if (widget.problem case final String problem)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Notice(
              icon: Icons.error_outline,
              text: problem,
              warning: true,
            ),
          ),
        CardColumns(
          maxColumns: 2,
          children: [
            RinseCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'In the shop',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Photograph it, and see whether you own one like it, what you '
                    'would wear it with and how fussy it is to wash.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  ButtonGroup(
                    children: [
                      FilledButton.icon(
                        onPressed: buy.photograph,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Take a photo'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => buy.photograph(fromGallery: true),
                        icon: const Icon(Icons.photo_library_outlined),
                        label: const Text('Choose a photo or screenshot'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            RinseCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Online',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _link,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    textInputAction: TextInputAction.go,
                    onSubmitted: (_) => _read(),
                    decoration: const InputDecoration(
                      labelText: 'Link to it',
                      hintText: 'https://',
                    ),
                  ),
                  const SizedBox(height: 12),
                  ButtonGroup(
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _read,
                        icon: const Icon(Icons.link),
                        label: const Text('Check this link'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          'Nothing is added to your wardrobe unless you say you bought it.',
          textAlign: isWide(context) ? null : TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _Answer extends ConsumerWidget {
  const _Answer({required this.state, required this.check, super.key});

  final BuyConsidering state;
  final PurchaseCheck check;

  Future<void> _bought(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    final saved = await ref.read(buyControllerProvider.notifier).bought();
    if (saved == null) {
      messenger.showSnackBar(
        const SnackBar(content: Text("It couldn't be saved. Try again.")),
      );
      return;
    }
    messenger.showSnackBar(
      SnackBar(content: Text('${saved.displayName} is in your wardrobe.')),
    );
    router.pushReplacement('/item/${saved.id.value}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final draft = state.draft;
    final type = draft.type.value;
    final outfits = check.outfits;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      child: ReadableBody(
        // Inside the padding, so the cards line up with the title.
        width: isWide(context) ? wideWidth - 32 : readableWidth,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            RinseCard(
              child: Row(
                children: [
                  if (state.shots.firstOrNull case final shot?)
                    ClipRRect(
                      borderRadius: context.rinse.tileBorderRadius,
                      child: Image.memory(
                        Uint8List.fromList(shot.image.bytes),
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                        cacheWidth: 264,
                      ),
                    )
                  else
                    ItemThumbnail(item: draft, size: 88),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          check.advice.label,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(draft.displayName, style: muted),
                        if (draft.purchase case final PurchaseInfo price)
                          Text(
                            formatMoney(price.price, price.currencyCode),
                            style: muted,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (state.guessed)
              const Notice(
                icon: Icons.link_off,
                text:
                    "The shop's page could not be read, so this comes from the "
                    'words in the link. Check the type and color below.',
                warning: true,
              ),
            CardColumns(
              children: [
                GroupCard(
                  title: 'Do you have one already?',
                  children: check.alike.isEmpty
                      ? [
                          ListTile(
                            title: Text(switch (check.sameTypeCount) {
                              0 =>
                                'Nothing like it, and no other ${_noun(type)}',
                              1 =>
                                'Nothing like it, but one other ${_noun(type)}',
                              final n =>
                                'Nothing like it, but $n others filed under '
                                    '${type.label}',
                            }),
                          ),
                        ]
                      : [
                          for (final item in check.alike.take(3))
                            ListTile(
                              leading: ItemThumbnail(item: item, size: 48),
                              title: Text(item.displayName),
                              subtitle: Text(
                                item.usage.timesWorn == 0
                                    ? 'Not worn yet'
                                    : item.usage.timesWorn == 1
                                    ? 'Worn once'
                                    : 'Worn ${item.usage.timesWorn} times',
                              ),
                              onTap: () =>
                                  context.push('/item/${item.id.value}'),
                            ),
                        ],
                ),
                if (outfits != null)
                  GroupCard(
                    title: 'What would you wear it with?',
                    children: [
                      ListTile(
                        title: Text(switch (outfits) {
                          0 => 'It goes with nothing you own yet',
                          1 => '1 outfit with clothes you own',
                          _ => '$outfits outfits with clothes you own',
                        }),
                        subtitle: outfits == 0
                            ? null
                            : const Text(
                                'Counted by color, pattern and occasion.',
                              ),
                      ),
                      if (check.goesWith.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final item in check.goesWith.take(6))
                                Tooltip(
                                  message: item.displayName,
                                  child: InkWell(
                                    borderRadius:
                                        context.rinse.tileBorderRadius,
                                    onTap: () =>
                                        context.push('/item/${item.id.value}'),
                                    child: Semantics(
                                      label: item.displayName,
                                      button: true,
                                      child: ItemThumbnail(
                                        item: item,
                                        size: 60,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                GroupCard(
                  title: 'How fussy is it to wash?',
                  children: [
                    ListTile(
                      title: Text(check.effort.label),
                      subtitle: Text(
                        [
                          for (final reason in check.effortReasons) '$reason.',
                          if (draft.careLabel == null)
                            check.effort == WashingEffort.unknown
                                ? 'The fabric is not known yet.'
                                : 'Judged from the fabric. The label has the last word.',
                        ].join(' '),
                      ),
                    ),
                  ],
                ),
                GroupCard(
                  title: 'Is this right?',
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          DropdownButtonFormField<ItemType>(
                            key: ValueKey(type),
                            initialValue: type,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Type',
                            ),
                            items: [
                              for (final option in ItemType.values)
                                DropdownMenuItem(
                                  value: option,
                                  child: Text(option.label),
                                ),
                            ],
                            onChanged: (picked) {
                              if (picked == null) return;
                              ref
                                  .read(buyControllerProvider.notifier)
                                  .setType(picked);
                            },
                          ),
                          const SizedBox(height: 16),
                          DropdownButtonFormField<ColorFamily>(
                            key: ValueKey(_familyOf(draft)),
                            initialValue: _familyOf(draft),
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Main color',
                            ),
                            items: [
                              for (final family in ColorFamily.values)
                                DropdownMenuItem(
                                  value: family,
                                  child: Row(
                                    children: [
                                      ColorDot(
                                        Color(0xFF000000 | family.swatch.rgb),
                                      ),
                                      const SizedBox(width: 10),
                                      Flexible(child: Text(family.label)),
                                    ],
                                  ),
                                ),
                            ],
                            onChanged: (picked) {
                              if (picked == null) return;
                              ref
                                  .read(buyControllerProvider.notifier)
                                  .setColor(picked);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
            ButtonGroup(
              gap: 12,
              children: [
                FilledButton.icon(
                  onPressed: state.saving ? null : () => _bought(context, ref),
                  icon: const Icon(Icons.add),
                  label: const Text('I bought it, add it'),
                ),
                TextButton(
                  onPressed: state.saving
                      ? null
                      : ref.read(buyControllerProvider.notifier).reset,
                  child: const Text('Check something else'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

String _noun(ItemType type) => type.label.toLowerCase();

ColorFamily? _familyOf(WardrobeItem item) =>
    switch (item.colors.value.dominant) {
      final ItemColor color => ColorFamily.of(color),
      null => null,
    };
