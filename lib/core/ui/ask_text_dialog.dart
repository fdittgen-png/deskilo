// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One short text asked over the form a person is filling in, such as the name of a new kind: the form keeps what was typed.
import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';
import 'app_text_field.dart';
import 'open_modal.dart';

/// Asks for one text of at most [maxLength] characters under [title]; null when the person goes back without one.
Future<String?> askText(BuildContext context, {required String title, required String label, required int maxLength}) =>
    showAppDialog<String>(
      context: context,
      builder: (_) => AskTextDialog(title: title, label: label, maxLength: maxLength),
    );

/// The dialog of [askText]: its button works once something is written.
@visibleForTesting
class AskTextDialog extends StatefulWidget {
  const AskTextDialog({super.key, required this.title, required this.label, required this.maxLength});

  final String title;

  /// The label of the field.
  final String label;
  final int maxLength;

  @override
  State<AskTextDialog> createState() => _AskTextState();
}

/// Holds the text while it is typed.
class _AskTextState extends State<AskTextDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(widget.title),
      content: AppTextField(
        key: const ValueKey('ask-text-field'),
        controller: _text,
        autofocus: true,
        label: widget.label,
        maxLength: widget.maxLength,
      ),
      actions: [
        TextButton(
          key: const ValueKey('ask-text-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        ValueListenableBuilder(
          valueListenable: _text,
          builder: (context, typed, _) => FilledButton(
            key: const ValueKey('ask-text-save'),
            onPressed: typed.text.trim().isEmpty ? null : () => Navigator.of(context).pop(typed.text.trim()),
            child: Text(l10n.commonSave),
          ),
        ),
      ],
    );
  }
}
