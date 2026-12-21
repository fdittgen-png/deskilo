// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3639 (studio S10) -- which session notices a person gets. Being told it is booked and a reminder before the start are
// the person's choice (yes until they say no); a place held for them and a session called off are always told. Whoever
// teaches also chooses what they are told about their own sessions: a place taken or cancelled at short notice, a
// session called off for too few people; the server offers those three only to them. While the business sells session
// passes, a person also chooses whether they are told their pass ends soon. The server reads the same choice just before
// it sends (session_notice_drop_reason), so a choice turned off after a notice was queued still holds.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show JsonReader, JsonShapeException;

/// A notice a person may turn off, by the word the server stores.
enum SessionNoticeKind {
  booked('session_booked'),
  reminder('session_reminder'),

  /// Offered to whoever teaches: somebody took a place in one of their sessions after its cancellation deadline.
  bookedLate('session_booked_late', teaching: true),

  /// Offered to whoever teaches: somebody cancelled their place in one of their sessions after that deadline.
  cancelledLate('session_cancelled_late', teaching: true),

  /// Offered to whoever teaches: one of their sessions was called off because too few people booked.
  belowMinimum('session_below_minimum', teaching: true),

  /// Offered while the business sells session passes: a pass, a trial or a membership the person holds ends soon.
  passEnding('session_pass_ending', passes: true),

  /// A kind this app does not know: kept by its word, never shown or written.
  unknown('');

  const SessionNoticeKind(this.wire, {this.teaching = false, this.passes = false});

  final String wire;

  /// Whether the kind is about the sessions a person teaches, and so offered only to whoever teaches.
  final bool teaching;

  /// Whether the kind is about what a person holds, and so offered only while the business sells session passes.
  final bool passes;

  static SessionNoticeKind fromWire(String? raw) {
    for (final k in values) {
      if (k != unknown && k.wire == raw) return k;
    }
    return unknown;
  }
}

/// One choice: [kind] and whether the person gets it. [raw] keeps the server's word.
class SessionNoticeChoice {
  const SessionNoticeChoice({
    required this.kind,
    required this.enabled,
    required this.raw,
  });

  final SessionNoticeKind kind;
  final bool enabled;
  final String raw;
}

/// The choices the server answers (`[{kind, enabled}]`), in its order, a kind this app does not know left out. A choice
/// that does not say yes or no is a shape error, never a default.
List<SessionNoticeChoice> sessionNoticeChoicesFromJson(Object? json) {
  final out = <SessionNoticeChoice>[];
  for (final item in json as List? ?? const []) {
    final r = JsonReader.of(item, context: 'session_notice_choice');
    final raw = r.string('kind');
    final kind = SessionNoticeKind.fromWire(raw);
    if (kind == SessionNoticeKind.unknown) continue;
    final enabled = r.raw('enabled');
    if (enabled is! bool) {
      throw JsonShapeException(
        'session_notice_choice',
        'enabled',
        'bool',
        '$enabled',
      );
    }
    out.add(SessionNoticeChoice(kind: kind, enabled: enabled, raw: raw));
  }
  return out;
}

/// Where a person's choices are read and changed, in one business.
abstract interface class SessionNoticeChoicesPort {
  Future<List<SessionNoticeChoice>> choices(String workspaceId);

  /// The person gets [kind] or not; answers every choice as [choices] does. Saying the same twice changes nothing.
  Future<List<SessionNoticeChoice>> choose(
    String workspaceId,
    SessionNoticeKind kind, {
    required bool enabled,
  });
}
