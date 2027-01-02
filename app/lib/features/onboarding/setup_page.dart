/// The page the setup screens share: one column, never wider than is easy to
/// read, that scrolls when the text is large or the window is short.
library;

import 'package:flutter/material.dart';

class SetupPage extends StatelessWidget {
  const SetupPage({required this.children, super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    ),
  );
}
