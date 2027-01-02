// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An open class place settled in memory, for the Demo and the tests: once, by a pass or by an invoice, as the server does.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../core/codes/dk_code.dart';
import '../domain/roster_payment.dart';
import '../domain/session_roster_refusal.dart';
import 'in_memory_session_roster.dart';

/// The [PlaceSettlementPort] in memory, on the places of [_roster].
class InMemoryPlaceSettlement implements PlaceSettlementPort {
  InMemoryPlaceSettlement(this._roster);

  final InMemorySessionRoster _roster;

  @override
  Future<PlacePaidBy> settle(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required SettleHow how,
  }) async {
    // a course is settled whole, whichever of its places is asked about
    if (_roster.courses case final courses? when courses.holds(bookingId)) {
      return courses.settle(workspaceId, requestId: requestId, bookingId: bookingId, how: how);
    }
    final place = _roster.placeOf(bookingId);
    final session = _roster.sessions
        .where((s) => s.places.any((p) => p.bookingId == bookingId) || s.courseOwed.any((o) => o.bookingId == bookingId))
        .firstOrNull;
    final owed = session?.courseOwed.where((o) => o.bookingId == bookingId).firstOrNull;
    final payment = place?.payment ?? owed?.payment;
    final memberId = place?.memberId ?? owed?.memberId;
    if (memberId == null || payment == null) throw _refused(DkCode.dko14, SessionRosterRefusal.unknown.wire);
    if (payment.paidBy case final paid?) {
      // the same place twice answers what paid it first; the other way is told
      if ((paid.kind == PlacePaidKind.invoice) == (how == SettleHow.invoice)) return paid;
      throw _refused(DkCode.dko14, SessionRosterRefusal.settled.wire);
    }
    if (payment.openMinor == null) throw _refused(DkCode.dko14, SessionRosterRefusal.nothingOpen.wire);
    final paid = _roster.payments?.pay(
      memberId,
      how,
      sessionId: session?.sessionId,
    );
    if (paid == null) throw _refused(DkCode.dko03, 'nothing_to_take');
    final settled = PlacePayment(currency: payment.currency, paidBy: paid);
    if (place != null) {
      _roster.replacePlace(place.withPayment(settled));
    } else {
      _roster.replaceOwed(session!, owed!.withPayment(settled));
    }
    return paid;
  }

  static PostgrestException _refused(String code, String reason) =>
      PostgrestException(message: 'refused', code: code, details: '{"reason": "$reason"}');
}
