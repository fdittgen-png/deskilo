// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 -- what a session notice's account entry says beyond its type, read from its payload: the session it speaks
// about, and for a session called off whether what paid for it comes back.
import 'workspace_event.dart';

/// The session [event] speaks about, or null when its payload names none.
String? noticeSessionIdOf(WorkspaceEvent event) =>
    switch (event.payload['session_id']) {
      final String id when id.isNotEmpty => id,
      _ => null,
    };

/// Whether a called-off session's [event] says what paid for it comes back.
bool noticePaidBackOf(WorkspaceEvent event) =>
    event.payload['paid_back'] == true;

/// The class a late check-in's or a substitute request's [event] asks about, by its service's name ('' when the payload
/// names none).
String lateCheckInServiceOf(WorkspaceEvent event) => switch (event.payload['service']) {
  final String name => name,
  _ => '',
};

/// The name of the pass a pass-ending [event] speaks about, as it was sold ('' when the payload names none).
String noticePassNameOf(WorkspaceEvent event) => switch (event.payload['pass']) {
  final String name => name,
  _ => '',
};

/// The last day of the pass a pass-ending [event] speaks about, a calendar date of the business; null when the payload
/// names none or not as a date.
DateTime? noticePassEndOf(WorkspaceEvent event) => switch (event.payload['valid_until']) {
  final String day => DateTime.tryParse(day),
  _ => null,
};
