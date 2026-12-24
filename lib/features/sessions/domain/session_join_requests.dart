// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class or a course one joins on request: how a session is joined, a person's request and its state, the answers of
// the server's commands (sending, deciding, withdrawing, a session's own way to join), and the port the app and the Demo
// answer them through. The server judges every rule (who may decide, when requests close, a full class); the only
// checks here are the lengths a field can show before anything is sent.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// The most characters a decline's reason may hold: the server's own bound, the same for every business.
const int declineReasonMax = 500;

/// How a person joins a class: by booking a place, or by sending a request the business decides.
enum SessionJoinMode {
  direct('direct'),
  request('request'),

  /// A way a newer server names: shown as not known, never written.
  unknown('');

  const SessionJoinMode(this.wire);

  /// The way as the server writes it.
  final String wire;

  /// The way [wire] names; null when nothing is set, [unknown] for a way this app does not know.
  static SessionJoinMode? of(String? wire) => wire == null || wire.isEmpty
      ? null
      : values.where((m) => m != unknown && m.wire == wire).firstOrNull ??
            unknown;
}

/// How a session is joined, worked out as the server does: with the classes on request off, every class is booked;
/// otherwise the session's own way, else its service's, else the business's setting, else a place is booked.
SessionJoinMode effectiveJoinMode({
  required bool requestsOn,
  SessionJoinMode? session,
  SessionJoinMode? service,
  SessionJoinMode? business,
}) => requestsOn
    ? (session ?? service ?? business ?? SessionJoinMode.direct)
    : SessionJoinMode.direct;

/// Where a request stands. [unknown] answers a state this app does not know.
enum JoinRequestState {
  requested('requested'),
  accepted('accepted'),
  declined('declined'),
  withdrawn('withdrawn'),
  lapsed('lapsed'),
  unknown('');

  const JoinRequestState(this.wire);

  final String wire;

  static JoinRequestState of(String? wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ??
      unknown;
}

/// What an accepted request gave the person: a place, or a turn on the waiting list.
enum JoinRequestOutcome {
  booked('booked'),
  waiting('waiting'),
  unknown('');

  const JoinRequestOutcome(this.wire);

  final String wire;

  static JoinRequestOutcome? of(String? wire) => wire == null
      ? null
      : values.where((o) => o != unknown && o.wire == wire).firstOrNull ??
            unknown;
}

/// One request of one person for a session, or for a course and all its occurrences, as `session_join_requests_v1`
/// lists it.
@immutable
class JoinRequest {
  const JoinRequest({
    required this.id,
    required this.memberId,
    required this.person,
    required this.state,
    required this.service,
    required this.startsAt,
    this.sessionId,
    this.courseSeriesId,
    this.message,
    this.lapsesAt,
    this.sentAt,
    this.decidedAt,
    this.reason,
    this.outcome,
    this.mayDecide = false,
  });

  /// Reads one entry of the server's list.
  factory JoinRequest.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_join_requests_v1');
    return JoinRequest(
      id: r.string('id'),
      sessionId: r.stringOrNull('session_id'),
      courseSeriesId: r.stringOrNull('course_series_id'),
      memberId: r.string('member_id'),
      person: r.stringOr('person'),
      state: JoinRequestState.of(r.stringOrNull('state')),
      message: r.stringOrNull('message'),
      lapsesAt: r.dateTimeOrNull('lapses_at'),
      sentAt: r.dateTimeOrNull('sent_at'),
      decidedAt: r.dateTimeOrNull('decided_at'),
      reason: r.stringOrNull('reason'),
      outcome: JoinRequestOutcome.of(r.stringOrNull('outcome')),
      service: r.stringOr('service'),
      startsAt: r.dateTime('starts_at'),
      mayDecide: r.boolOr('may_decide', fallback: false),
    );
  }

  final String id;

  /// The session asked for; null for a course, asked for whole.
  final String? sessionId;
  final String? courseSeriesId;
  final String memberId;

  /// The person's name, as the business knows them.
  final String person;
  final JoinRequestState state;

  /// What the person wrote with the request; null when nothing.
  final String? message;

  /// When the request lapses if nobody answered it: the requests' close before the start.
  final DateTime? lapsesAt;
  final DateTime? sentAt;
  final DateTime? decidedAt;

  /// Why it was declined, when whoever declined said so.
  final String? reason;
  final JoinRequestOutcome? outcome;

  /// The class's name and the start of the session (of a course's first occurrence to come).
  final String service;
  final DateTime startsAt;

  /// The caller may accept or decline it (staff, or the session's practitioner where the business allows it).
  final bool mayDecide;

  /// The request still waits for an answer.
  bool get waits => state == JoinRequestState.requested;

  /// Whether it asks for [sessionId], or for the course [courseSeriesId] belongs to.
  bool concerns(String sessionId, String? courseSeriesId) =>
      this.sessionId == sessionId ||
      (courseSeriesId != null && this.courseSeriesId == courseSeriesId);
}

/// The request sent last for [sessionId], or for the course [courseSeriesId] it belongs to, among [requests]; null when
/// there is none.
JoinRequest? latestJoinRequest(List<JoinRequest> requests, String sessionId, String? courseSeriesId) {
  JoinRequest? latest;
  for (final request in requests) {
    if (!request.concerns(sessionId, courseSeriesId)) continue;
    final sent = request.sentAt, before = latest?.sentAt;
    if (latest == null || (sent != null && before != null && sent.isAfter(before))) latest = request;
  }
  return latest;
}

/// The server's answer to a request sent, decided or withdrawn. [replayed] when the same request id was answered before.
@immutable
class JoinRequestAnswer {
  const JoinRequestAnswer({
    required this.joinRequestId,
    required this.state,
    this.outcome,
    this.waitingPosition,
    this.lapsesAt,
    this.replayed = false,
  });

  factory JoinRequestAnswer.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'session_join_request_answer');
    return JoinRequestAnswer(
      joinRequestId: r.string('join_request_id'),
      state: JoinRequestState.of(r.stringOrNull('state')),
      outcome: JoinRequestOutcome.of(r.stringOrNull('outcome')),
      waitingPosition: r.intOrNull('waiting_position'),
      lapsesAt: r.dateTimeOrNull('lapses_at'),
      replayed: r.boolOr('replayed', fallback: false),
    );
  }

  final String joinRequestId;
  final JoinRequestState state;
  final JoinRequestOutcome? outcome;
  final int? waitingPosition;
  final DateTime? lapsesAt;
  final bool replayed;
}

/// A session's own way to join beside the one it would follow without it (its service's, else the business's).
@immutable
class SessionJoinChoice {
  const SessionJoinChoice({this.own, this.service});

  /// The session's own way; null when it follows its service.
  final SessionJoinMode? own;

  /// Its service's way; null when the service follows the business.
  final SessionJoinMode? service;
}

/// Whether [text] is longer than [max] characters once trimmed, counted in code points as the server counts a message
/// or a reason.
bool joinTextTooLong(String text, int max) => text.trim().runes.length > max;

/// Where requests are read and sent: the server, or the Demo.
abstract interface class SessionJoinRequestPort {
  /// The waiting requests the caller may decide, of [sessionId] or of every session when null.
  Future<List<JoinRequest>> waiting(String workspaceId, {String? sessionId});

  /// The caller's own requests for sessions to come, in every state.
  Future<List<JoinRequest>> mine(String workspaceId);

  /// Sends [memberId]'s request for [sessionId] (or for the course [courseSeriesId], whole) with an optional [message].
  Future<JoinRequestAnswer> send(
    String workspaceId, {
    required String requestId,
    String? sessionId,
    String? courseSeriesId,
    required String memberId,
    String? message,
  });

  /// Accepts or declines [joinRequestId]; a decline may say [reason].
  Future<JoinRequestAnswer> decide(
    String workspaceId, {
    required String requestId,
    required String joinRequestId,
    required bool accept,
    String? reason,
  });

  /// Withdraws [joinRequestId] while it waits.
  Future<JoinRequestAnswer> withdraw(
    String workspaceId, {
    required String requestId,
    required String joinRequestId,
  });

  /// [sessionId]'s own way to join and its service's.
  Future<SessionJoinChoice> joinModeOf(String workspaceId, String sessionId);

  /// Sets [sessionId]'s own way to join ([mode] null: as its service sets it); answers the way it now has.
  Future<SessionJoinMode> setJoinMode(
    String workspaceId,
    String sessionId,
    SessionJoinMode? mode,
  );
}
