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

/// The absence [event] asks for, or null when its payload names none.
String? askedAbsenceIdOf(WorkspaceEvent event) => switch (event.payload['absence_id']) {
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

/// The room a practitioner's reservation [event] asks for, by its name ('' when the payload names none).
String reservedRoomOf(WorkspaceEvent event) => switch (event.payload['room']) {
  final String name => name,
  _ => '',
};

/// The reservation a notice about a room speaks of, and when it runs; a part the payload does not name is null.
({String? reservationId, DateTime? startsAt, DateTime? endsAt}) noticedRoomOf(WorkspaceEvent event) {
  DateTime? at(String key) => switch (event.payload[key]) {
    final String text => DateTime.tryParse(text),
    _ => null,
  };
  return (
    reservationId: switch (event.payload['room_reservation_id']) {
      final String id when id.isNotEmpty => id,
      _ => null,
    },
    startsAt: at('starts_at'),
    endsAt: at('ends_at'),
  );
}

/// The teacher a `session_teacher_account` [event] speaks about ('' when the payload names none), and whether the reader is linked
/// to them from then on.
({String teacher, bool linked}) teacherAccountOf(WorkspaceEvent event) => (
  teacher: switch (event.payload['practitioner']) {
    final String name => name,
    _ => '',
  },
  linked: event.payload['linked'] == true,
);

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

/// What a decision on a request to join a class gave: a place, a waiting entry, a refusal, a lapse unanswered; [unknown]
/// for a word a newer server writes.
enum SessionRequestAnswer { booked, waiting, declined, lapsed, unknown }

/// The decision a request's [event] records, and the reason given when it was declined (null when none was). The
/// person's notice carries it under `request` and its kind says accepted or declined; the staff's audit entry carries
/// the request's final `state` and `outcome` at the top of its payload.
({SessionRequestAnswer answer, String? reason}) sessionRequestAnswerOf(WorkspaceEvent event) {
  final Map<String, Object?> facts = switch (event.payload['request']) {
    final Map<String, Object?> request => request,
    _ => event.payload,
  };
  final waiting = facts['outcome'] == 'waiting';
  final answer = switch (event.type) {
    EventType.sessionRequestAccepted => waiting ? SessionRequestAnswer.waiting : SessionRequestAnswer.booked,
    EventType.sessionRequestDeclined => SessionRequestAnswer.declined,
    _ => switch (facts['state']) {
      'accepted' => waiting ? SessionRequestAnswer.waiting : SessionRequestAnswer.booked,
      'declined' => SessionRequestAnswer.declined,
      'lapsed' => SessionRequestAnswer.lapsed,
      _ => SessionRequestAnswer.unknown,
    },
  };
  final reason = switch (facts['reason']) {
    final String text when text.trim().isNotEmpty => text.trim(),
    _ => null,
  };
  return (answer: answer, reason: reason);
}
