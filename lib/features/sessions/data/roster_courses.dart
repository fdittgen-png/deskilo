// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the rosters in memory ask about the courses among their sessions. A course is booked, owed and paid whole, so its
// places are kept by whoever keeps the course (the Demo's), and the rosters read them there.
import '../domain/roster_payment.dart';
import '../domain/session_roster.dart';

/// The sessions of courses beside the rosters in memory.
abstract interface class RosterCourses {
  /// The rosters of the sessions of courses, each place saying what its whole course owes and what paid it.
  Iterable<SessionRoster> get rosters;

  /// The roster of [sessionId]; null for a session of no course.
  SessionRoster? rosterOf(String sessionId);

  /// Keeps the places of [roster], a session of a course, as the desk changed them.
  void keep(SessionRoster roster);

  /// Every course still owed, once, with its first session.
  Iterable<({SessionRoster session, PlacePayment payment})> get open;

  /// Whether [bookingId] is or was a place of a course booked whole.
  bool holds(String bookingId);

  /// The business gave up the place [bookingId] of a course.
  void dropped(String bookingId);

  /// Settles the whole course [bookingId] is a place of.
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  });
}
