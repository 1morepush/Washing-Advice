/// Asking the app a question.
///
/// Everything else here answers a question the app chose: what is this
/// garment, what goes with what, which loads to run. This is the one place the
/// user gets to ask their own, which is worth having because most laundry
/// questions are not ones a screen can anticipate — what the triangle with two
/// lines means, whether a jumper that says 30° can go at 40°, how much
/// detergent for half a drum.
///
/// It knows the wardrobe, so "can I tumble dry the navy jumper" works without
/// explaining what the navy jumper is. What it deliberately cannot do is
/// *change* anything: it has no way to add a garment, start a wash, or edit a
/// care label. An assistant that could act on a misread question is a much
/// worse thing to have than one that can only answer.
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../widgets/back_navigation.dart';
import '../../widgets/rinse_kit.dart';
import 'chat_controller.dart';

/// Openers, shown on an empty screen.
///
/// An empty chat box is a hard thing to start using — it asks you to guess
/// what it is for. These are the three shapes of question this can actually
/// answer, so the first one is a tap rather than a leap.
const _openers = [
  'What does the triangle symbol mean?',
  'How much detergent for a half load?',
  'Can I wash towels with bedding?',
];

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key});

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _send() {
    final text = _input.text;
    if (text.trim().isEmpty) return;
    _input.clear();
    ref.read(chatControllerProvider.notifier).ask(text);
    _toBottom();
  }

  /// Puts an opener in the box rather than asking it.
  ///
  /// Tapping a suggestion is not the same as agreeing with its wording. "How
  /// much detergent for a half load?" is nearly the question somebody has, and
  /// sending it blind takes away the half-second in which they would have made
  /// it theirs — for a wool wash, in hard water, in the machine they actually
  /// own.
  void _offer(String opener) {
    _input
      ..text = opener
      ..selection = TextSelection.collapsed(offset: opener.length);
    _focus.requestFocus();
  }

  /// Scrolls after the frame that adds the message, not before it.
  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatControllerProvider);
    ref.listen(chatControllerProvider, (_, _) => _toBottom());

    return Scaffold(
      appBar: ReadableAppBar(
        leading: backLeading(context, '/more'),
        title: const Text('Ask'),
        actions: [
          if (!state.isEmpty)
            IconButton(
              onPressed: ref.read(chatControllerProvider.notifier).clear,
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Clear',
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: state.isEmpty
                ? _Empty(onPick: _offer)
                : LayoutBuilder(
                    builder: (context, constraints) => ListView.builder(
                      controller: _scroll,
                      padding:
                          const EdgeInsets.all(16) +
                          readableMargin(constraints.maxWidth),
                      itemCount:
                          state.messages.length + (state.waiting ? 1 : 0),
                      itemBuilder: (context, index) =>
                          index < state.messages.length
                          ? _Bubble(message: state.messages[index])
                          : const _Thinking(),
                    ),
                  ),
          ),
          ReadableBody(
            child: _InputBar(
              controller: _input,
              focusNode: _focus,
              enabled: !state.waiting,
              onSend: _send,
            ),
          ),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({required this.onPick});

  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: messageWidth),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const IconBadge(Icons.chat_bubble_outline),
              const SizedBox(height: 20),
              Text(
                'Ask about laundry',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'It knows what is in your wardrobe, so you can ask about a '
                'garment by name. It cannot change anything — it only answers. '
                'Tap one to start, and edit it before you send.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final opener in _openers)
                    ActionChip(
                      label: Text(opener),
                      onPressed: () => onPick(opener),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = message.fromUser;

    final scheme = theme.colorScheme;

    // Mine: the accent, pill-shaped with a small corner towards the speaker.
    // The app's: a card, so it reads as the page talking back. A failure keeps
    // the error colours whoever it was meant for.
    final background = message.failed
        ? scheme.errorContainer
        : mine
        ? scheme.primary
        : scheme.surfaceContainerLowest;
    final foreground = message.failed
        ? scheme.onErrorContainer
        : mine
        ? scheme.onPrimary
        : scheme.onSurface;

    final rinse = context.rinse;
    const big = Radius.circular(20);
    const small = Radius.circular(6);
    final radius = BorderRadius.only(
      topLeft: big,
      topRight: big,
      bottomLeft: mine ? big : small,
      bottomRight: mine ? small : big,
    );

    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        constraints: BoxConstraints(
          // Never the full width. A bubble that reaches both edges stops
          // reading as one side of a conversation.
          maxWidth:
              math.min(MediaQuery.sizeOf(context).width, readableWidth) * 0.82,
        ),
        decoration: BoxDecoration(
          color: background,
          borderRadius: radius,
          boxShadow: mine || message.failed ? null : rinse.cardShadow,
          border: mine || message.failed || rinse.cardEdge == BorderSide.none
              ? null
              : Border.fromBorderSide(rinse.cardEdge),
        ),
        child: SelectableText(
          message.text,
          style: theme.textTheme.bodyLarge?.copyWith(color: foreground),
        ),
      ),
    );
  }
}

/// Three dots, while an answer is on its way.
class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: context.rinse
            .cardDecoration(theme.colorScheme.surfaceContainerLowest)
            .copyWith(borderRadius: BorderRadius.circular(20)),
        child: SizedBox(
          width: 18,
          height: 18,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.onSend,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          12,
          8,
          12,
          MediaQuery.viewInsetsOf(context).bottom > 0 ? 8 : 12,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                decoration: InputDecoration(
                  hintText: 'Ask a question',
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerLowest,
                  border: _pill(BorderSide.none),
                  enabledBorder: _pill(context.rinse.cardEdge),
                  disabledBorder: _pill(context.rinse.cardEdge),
                  focusedBorder: _pill(
                    BorderSide(color: theme.colorScheme.primary, width: 2),
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: enabled ? onSend : null,
              icon: const Icon(Icons.arrow_upward),
              tooltip: 'Send',
            ),
          ],
        ),
      ),
    );
  }
}

OutlineInputBorder _pill(BorderSide side) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(28),
  borderSide: side,
);
