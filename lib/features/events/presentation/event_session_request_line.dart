// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of a request to join a class: what the person is told of the decision (accepted with a place or a waiting
// entry, or declined with the reason given), and the decision's audit entry as staff read it (who accepted or declined,
// or that it lapsed unanswered).
import '../../../l10n/app_localizations.dart';
import '../domain/session_notice_from_json.dart';
import '../domain/workspace_event.dart';

/// The line of a `session_request_accepted`, `session_request_declined` or `session_join_request` [event]; [actor] is
/// who decided, for the audit entry.
String sessionRequestLine(AppLocalizations l10n, WorkspaceEvent event, String actor) {
  final (:answer, :reason) = sessionRequestAnswerOf(event);
  final service = lateCheckInServiceOf(event);
  // the person's own notice speaks to them; the audit entry names who decided
  if (event.type != EventType.sessionJoinRequest) {
    return switch (answer) {
      SessionRequestAnswer.waiting => l10n.eventSessionRequestAcceptedWaiting,
      SessionRequestAnswer.booked => l10n.eventSessionRequestAccepted,
      _ when reason != null => l10n.eventSessionRequestDeclinedReason(reason),
      _ => l10n.eventSessionRequestDeclined,
    };
  }
  return switch (answer) {
    SessionRequestAnswer.booked || SessionRequestAnswer.waiting => l10n.eventSessionJoinRequestAccepted(actor, service),
    SessionRequestAnswer.declined => l10n.eventSessionJoinRequestDeclined(actor, service),
    _ => l10n.eventSessionJoinRequestLapsed(service),
  };
}
