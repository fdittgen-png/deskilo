// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the server refused who leads a class, or the places of one date (DKO01, and DKO02 for a leader taken elsewhere): the
// reason its detail names. Pure: a detail that is no JSON text, or names no reason of these, is none, never thrown.

/// What the server refuses about the leaders of a class.
enum SessionLeaderRefusalReason {
  malformed('leaders_malformed'),
  leadNotTeacher('lead_not_teacher'),
  leadDiffers('lead_differs'),
  order('leaders_order'),
  twice('leader_twice'),
  tooMany('too_many_leaders'),
  notActive('leader_not_active'),

  /// Someone is named as a teacher of a service they do not give.
  service('leader_service'),

  /// Someone is named as a teacher who does not teach in the activity of the class.
  activity('leader_activity'),

  /// An engagement is chosen for someone who does not teach the session.
  notTeaching('leader_unknown'),
  appointment('appointment_one_leader'),

  /// The session is completed or called off.
  frozen('leaders_frozen'),
  taken('leader_taken'),

  /// The places of one date are set below those booked.
  placesBooked('places_booked');

  const SessionLeaderRefusalReason(this.wire);

  /// The reason as the server writes it.
  final String wire;
}

/// A refusal about the leaders of a class, with the number it names: the most leaders there may be, or the places booked.
class SessionLeaderRefusal {
  const SessionLeaderRefusal(this.reason, [this.count = 0]);

  final SessionLeaderRefusalReason reason;
  final int count;

  /// The refusal the server's [details] name; null when they are about something else.
  static SessionLeaderRefusal? of(String? details) {
    final text = details ?? '';
    final wire = _reason.firstMatch(text)?.group(1);
    final reason = SessionLeaderRefusalReason.values.where((r) => r.wire == wire).firstOrNull;
    if (reason == null) return null;
    return SessionLeaderRefusal(reason, int.tryParse(_count.firstMatch(text)?.group(1) ?? '') ?? 0);
  }

  static final _reason = RegExp(r'"reason":\s*"(\w+)"');
  static final _count = RegExp(r'"(?:max|booked)":\s*(\d+)');
}
