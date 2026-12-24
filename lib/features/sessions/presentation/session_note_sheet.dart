// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5253 -- a session's logistical note written again from its roster: the sheet says what the note is for (the
// session's logistics, never a client's health or case, which belong to the client records), takes at most 500
// characters, and saves it whole; empty removes it. A lost answer is saved again safely: the session keeps one note. A
// refusal stays in the sheet in the server's words.
import 'package:flutter/material.dart';

import '../../../core/backend/connection_outcome.dart' show leftOutcomeUnknown;
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/session_note.dart';
import '../providers/session_note_providers.dart';
import 'roster_refusal_text.dart';

/// Opens the note of [note]'s session to write it again; true when it was saved.
Future<bool> showSessionNoteSheet(
  BuildContext context, {
  required String workspaceId,
  required SessionNote note,
}) {
  final l10n = context.l10n;
  final text = TextEditingController(text: note.text ?? '');
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.sessionNoteTitle,
      submitLabel: l10n.sessionNoteSave,
      submitKey: const ValueKey('session-note-save'),
      onDispose: text.dispose,
      onSubmit: () async {
        try {
          await ref
              .read(sessionNotePortProvider)
              .write(
                workspaceId,
                sessionId: note.sessionId,
                text: text.text.trim(),
              );
        } on Object catch (e, st) {
          // the same note sent again keeps the same note: a lost answer is saved again safely
          if (leftOutcomeUnknown(e)) return l10n.sessionNoteLost;
          TraceLogger.instance.warn(
            'sessions',
            'the session note was refused',
            error: e,
            stackTrace: st,
          );
          return knownRefusalText(l10n, e) ?? sessionNotDoneText(l10n, e);
        }
        ref.invalidate(
          sessionNoteProvider((
            workspaceId: workspaceId,
            sessionId: note.sessionId,
          )),
        );
        if (ref.context.mounted) {
          AppSnack.success(ref.context, l10n.sessionNoteSaved);
        }
        return null;
      },
      builder: (context, refresh) => [
        AppTextField(
          controller: text,
          label: l10n.sessionNoteField,
          helper: l10n.sessionNoteHelper,
          maxLines: 4,
          maxLength: sessionNoteMaxLength,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    ),
  );
}
