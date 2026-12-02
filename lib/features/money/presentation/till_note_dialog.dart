// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4583 -- the customer's note of a sale: what the receipt prints under the payment. The basket shows it under its
// lines and a till layout in its note cell, each with the action that changes it; the dialog answers the note as typed
// (empty takes it away), or null when it was cancelled.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/counter_till.dart' show tillNoteMaxLength;
import 'till_session.dart';

/// The customer's note of the sale on [session]'s screen and the action that changes it, while the sale is open.
/// Offline, a sale keeps no note and the till says so. [centered] lays it out for a layout's cell.
class TillNoteControl extends StatelessWidget {
  const TillNoteControl({
    super.key,
    required this.session,
    this.centered = false,
  });

  final TillSession session;
  final bool centered;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      session.note,
      session.state,
      session.offline,
    ]),
    builder: (context, _) {
      final l10n = context.l10n;
      final align = centered ? TextAlign.center : TextAlign.start;
      if (session.offline.value.active) {
        return Text(
          key: const ValueKey('till-note-offline'),
          l10n.tillNoteOffline,
          textAlign: align,
        );
      }
      final s = session.state.value;
      final note = session.note.value;
      final open = s.sold == null && !s.unconfirmed && s.card == null;
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: centered
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          if (note.isNotEmpty)
            Text(key: const ValueKey('till-note-text'), note, textAlign: align),
          if (open)
            TextButton.icon(
              key: const ValueKey('till-note-edit'),
              onPressed: () => unawaited(_edit(context, note)),
              icon: const Icon(Icons.edit_note),
              label: Text(note.isEmpty ? l10n.tillNoteAdd : l10n.tillNoteTitle),
            ),
        ],
      );
    },
  );

  Future<void> _edit(BuildContext context, String note) async {
    final next = await showTillNoteDialog(context, initial: note);
    if (next != null) await session.setNote(next);
  }
}

/// Asks the customer's note, starting from [initial].
Future<String?> showTillNoteDialog(
  BuildContext context, {
  required String initial,
}) => showDialog<String>(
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
