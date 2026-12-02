// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4583 -- the customer's note of a sale: what the receipt prints under the payment. Answers the note as typed (empty
// takes the note away), or null when it was cancelled.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/counter_till.dart' show tillNoteMaxLength;

/// Asks the customer's note, starting from [initial].
Future<String?> showTillNoteDialog(BuildContext context, {required String initial}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NoteDialog(initial: initial),
    );

class _NoteDialog extends StatefulWidget {
  const _NoteDialog({required this.initial});

  final String initial;

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _note = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.tillNoteTitle),
      content: AppTextField(
        key: const ValueKey('till-note-field'),
        controller: _note,
        label: l10n.tillNoteTitle,
        helper: l10n.tillNoteHint,
        maxLines: 4,
        maxLength: tillNoteMaxLength,
        autofocus: true,
      ),
      actions: [
        TextButton(
          key: const ValueKey('till-note-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('till-note-save'),
          onPressed: () => Navigator.of(context).pop(_note.text.trim()),
          child: Text(material.saveButtonLabel),
        ),
      ],
    );
  }
}
