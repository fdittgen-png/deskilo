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
  // the notice carries the decision under `request`; the audit entry carries it at the top of its payload
  final request = switch (event.payload['request']) {
    final Map<String, dynamic> facts => facts,
    _ => event.payload,
  };
  final reason = switch (request['reason']) {
    final String text when text.trim().isNotEmpty => text.trim(),
    _ => null,
  };
  final service = lateCheckInServiceOf(event);
  return switch (event.type) {
    EventType.sessionRequestAccepted => request['outcome'] == 'waiting'
        ? l10n.eventSessionRequestAcceptedWaiting
        : l10n.eventSessionRequestAccepted,
    EventType.sessionRequestDeclined => reason == null
        ? l10n.eventSessionRequestDeclined
        : l10n.eventSessionRequestDeclinedReason(reason),
    _ => switch (request['state']) {
      'accepted' => l10n.eventSessionJoinRequestAccepted(actor, service),
      'declined' => l10n.eventSessionJoinRequestDeclined(actor, service),
      _ => l10n.eventSessionJoinRequestLapsed(service),
    },
  };
}
