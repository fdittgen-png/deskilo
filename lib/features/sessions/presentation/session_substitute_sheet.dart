// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5255 -- a practitioner asks for a substitute for a session of their own, still to come: the sheet says what happens
// (those who plan sessions decide; the practitioner stays until a planner changes it), takes an optional note, and its
// button sends the request once. An answer that never came is sent again with the same request id: it never sends
// twice. A refusal stays in the sheet in the server's words.
import 'package:flutter/material.dart';

import '../../../core/backend/connection_outcome.dart' show leftOutcomeUnknown;
import '../../../core/backend/sent_requests.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/refusal_text.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../money/providers/activity_words_provider.dart';
import '../domain/session_roster.dart';
import '../domain/session_substitute.dart';
import '../providers/session_roster_providers.dart';
import 'roster_refusal_text.dart';

/// Opens the substitute request of [session]; true when the request was sent.
Future<bool> showSubstituteSheet(
  BuildContext context, {
  required String workspaceId,
  required RosterDaySession session,
}) {
  final l10n = context.l10n;
  final format = businessClockFormatOf(context);
  final when = '${format.dates(DateShape.weekdayDate).format(session.startsAt)} ${format.time(session.startsAt)}';
  final note = TextEditingController();
  final intent = SameIntent();
  return showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.sessionSubstituteAsk,
      submitLabel: l10n.sessionSubstituteSend,
      submitKey: const ValueKey('substitute-send'),
      onDispose: note.dispose,
      onSubmit: () async {
        final text = note.text.trim();
        try {
          final requestId = intent.idFor(text);
          await sentRequests.send(
            requestId,
            () => ref
                .read(sessionSubstitutePortProvider)
                .ask(workspaceId, requestId: requestId, sessionId: session.id, note: text),
          );
        } on Object catch (e, st) {
          // a lost answer keeps the request id: sending again asks for the first answer
          if (leftOutcomeUnknown(e)) return l10n.sessionSubstituteLost;
          TraceLogger.instance.warn('sessions', 'the substitute request was refused', error: e, stackTrace: st);
          return knownRefusalText(l10n, e) ?? sessionNotDoneText(l10n, e);
        }
        if (ref.context.mounted) {
          final activity = ref.read(serviceActivityWordsProvider(workspaceId)).named(session.service);
          AppSnack.success(
            ref.context,
            activity == null ? l10n.sessionSubstituteSent : l10n.sessionSubstituteSentActivity,
          );
        }
        return null;
      },
      builder: (context, refresh) => [
        Text(
          // a sentence cannot take the activity's own word, so it names nobody
          ref.watch(serviceActivityWordsProvider(workspaceId)).named(session.service) == null
              ? l10n.sessionSubstituteLead(session.service, when)
              : l10n.sessionSubstituteLeadActivity(session.service, when),
          key: const ValueKey('substitute-lead'),
        ),
        const FormGap(),
        AppTextField(
          controller: note,
          label: l10n.sessionSubstituteNote,
          helper: l10n.sessionSubstituteNoteHelper,
          maxLines: 4,
          maxLength: substituteNoteMaxLength,
          textCapitalization: TextCapitalization.sentences,
        ),
      ],
    ),
  );
}
