// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5253 -- a session's logistical note on its roster, on the phone's page and in the pane beside the day's classes at the
// desk: the note, who wrote it last and when, and writing it again. Who may not see this session's note (another
// practitioner's session, without the booking rights) sees nothing of it. The sheet says what the note is for: the
// session's logistics, never a client's health or case, which belong to the client records.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/ui/async_read_body.dart';
import '../domain/session_note.dart';
import '../domain/session_roster_refusal.dart';
import '../providers/session_note_providers.dart';
import 'session_note_sheet.dart';

/// The note of [sessionId] on its roster; nothing for whoever may not read it.
class SessionNoteCard extends ConsumerWidget {
  const SessionNoteCard({
    required this.workspaceId,
    required this.sessionId,
    super.key,
  });

  final String workspaceId;
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, sessionId: sessionId);
    final value = ref.watch(sessionNoteProvider(key));
    return switch (value) {
      // who may not see this session's note sees nothing of it; every other failed read is the shared view's
      AsyncError(:final error) when _notTheirs(error) =>
        const SizedBox.shrink(),
      _ => AsyncReadBody<SessionNote>.part(
        value: value,
        onRetry: () => ref.invalidate(sessionNoteProvider(key)),
        data: (note) => Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: _Note(note: note, workspaceId: workspaceId),
        ),
      ),
    };
  }
}

/// Whether [error] says the caller may not see this session's note: no roster right, or another practitioner's session.
bool _notTheirs(Object error) => switch (refusalCodeOf(error)) {
  (code: DkCode.dkn01, details: _) => true,
  (code: DkCode.dko14, :final details) =>
    SessionRosterRefusal.ofDetails(details) == SessionRosterRefusal.notAssigned,
  _ => false,
};

class _Note extends StatelessWidget {
  const _Note({required this.note, required this.workspaceId});

  final SessionNote note;
  final String workspaceId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = businessClockFormatOf(context);
    final at = note.writtenAt;
    final when = at == null
        ? null
        : '${format.dates(DateShape.weekdayDate).format(format.wall(at))} ${format.time(at)}';
    final by = note.writtenBy ?? '';
    return Card(
      key: const ValueKey('session-note'),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.sessionNoteTitle, style: theme.textTheme.titleSmall),
            const SizedBox(height: AppSpacing.xs),
            Text(
              note.isWritten ? note.text! : l10n.sessionNoteNone,
              key: const ValueKey('session-note-text'),
            ),
            if (note.isWritten && when != null)
              Text(
                by.isEmpty
                    ? l10n.sessionNoteWrittenAt(when)
                    : l10n.sessionNoteWrittenBy(by, when),
                key: const ValueKey('session-note-written'),
                style: theme.textTheme.bodySmall,
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                key: const ValueKey('session-note-edit'),
                icon: const Icon(Icons.edit_note_outlined),
                label: Text(
                  note.isWritten ? l10n.sessionNoteEdit : l10n.sessionNoteWrite,
                ),
                onPressed: () => showSessionNoteSheet(
                  context,
                  workspaceId: workspaceId,
                  note: note,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
