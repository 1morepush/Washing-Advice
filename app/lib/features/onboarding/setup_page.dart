/// The page the setup screens share: one column, never wider than is easy to
/// read, that scrolls when the text is large or the window is short.
library;

import 'package:flutter/material.dart';

/// What the app bar over a [SetupPage] lines its title up with: the column, and
/// the space an app bar leaves beside a title.
const setupPageWidth = _column + 32;

const _column = 520.0;

class SetupPage extends StatelessWidget {
  const SetupPage({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _column),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}
