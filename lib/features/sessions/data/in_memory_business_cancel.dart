// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business's cancel sheet in memory, for the Demo and the tests, beside the in-memory rosters: a booked place is
// cancelled by the business and leaves its roster; the same request answers the same. The rosters in memory keep no
// deposit, so nothing is returned and no compensation is offered here; one asked anyway is refused as the server
// refuses it.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/business_cancel.dart';
import '../domain/session_roster.dart';
import 'in_memory_session_roster.dart';

/// The [BusinessCancelPort] of the in-memory rosters.
class InMemoryBusinessCancel implements BusinessCancelPort {
  InMemoryBusinessCancel(this._roster);

  final InMemorySessionRoster _roster;
  final Map<String, BusinessCancelAnswer> _answers = {};

  /// The bookings the business cancelled, in order, for a test that proves it.
  final List<String> cancelled = [];

  @override
  Future<BusinessCancelOffer> offer(String workspaceId, {required String bookingId}) async {
    if (!_holds(bookingId)) throw _refused(DkCode.dko09, 'unknown');
    return BusinessCancelOffer(bookingId: bookingId, arrhes: false, compensationMinor: 0);
  }

  @override
  Future<BusinessCancelAnswer> cancel(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required int compensationMinor,
  }) async {
    if (_answers[requestId] case final done?) return done;
    if (!_holds(bookingId)) throw _refused(DkCode.dko09, 'unknown');
    // a marked place keeps its record until the attendance is corrected
    if (_roster.placeOf(bookingId)?.state case RosterPlaceState.attended || RosterPlaceState.noShow) {
      throw _refused(DkCode.dko09, 'attendance_marked');
    }
    // no deposit is kept in memory: there are no arrhes to compensate
    if (compensationMinor != 0) throw _refused(DkCode.dko08, 'compensation');
    _roster.dropPlace(bookingId);
    cancelled.add(bookingId);
    return _answers[requestId] = BusinessCancelAnswer(bookingId: bookingId, late: false, side: 'business');
  }

  bool _holds(String bookingId) => _roster.sessions.any((s) => s.places.any((p) => p.bookingId == bookingId));

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(message: 'refused', code: code, details: '{"reason": "$reason"}');
}
