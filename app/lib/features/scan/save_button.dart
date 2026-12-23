/// The button that saves what was scanned, and says that it is saving.
///
/// Saving is not instant: each garment's cutout is made as it is stored, a few
/// seconds apiece on a phone, so forty garments are a couple of minutes. A
/// button that did not react for that long got tapped again, and the second
/// tap stored every photograph twice.
library;

import 'package:flutter/material.dart';

class SaveButton extends StatefulWidget {
  const SaveButton({
    required this.label,
    required this.onSave,
    this.total = 1,
    this.icon,
    super.key,
  });

  final String label;

  /// Does the saving, calling back with how many are done; null when there is
  /// nothing to save.
  final Future<void> Function(void Function(int done) progress)? onSave;

  /// How many are being saved, for "Saving 3 of 40".
  final int total;

  final IconData? icon;

  @override
  State<SaveButton> createState() => _SaveButtonState();
}

class _SaveButtonState extends State<SaveButton> {
  bool _saving = false;
  int _done = 0;
  int _of = 1;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _done = 0;
      _of = widget.total;
    });
    try {
      await widget.onSave!((done) {
        if (mounted) setState(() => _done = done);
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final onPressed = widget.onSave == null || _saving ? null : _save;
    final label = Text(
      !_saving
          ? widget.label
          : _of > 1
          ? 'Saving ${_done + 1} of $_of…'
          : 'Saving…',
    );
    if (!_saving && widget.icon == null) {
      return FilledButton(onPressed: onPressed, child: label);
    }
    return FilledButton.icon(
      onPressed: onPressed,
      icon: _saving
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(widget.icon),
      label: label,
    );
  }
}
