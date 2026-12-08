// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- what the Demo's reservations answer: a booking by its id, the export, a window of the plan (after the
// day-end sweep), and the outcome of a request whose answer was lost.
import '../fixture_clock.dart';
import 'demo_reservation_book.dart';
import 'demo_reservation_rules.dart';
import 'demo_reservations_domain.dart';

class DemoReservationReads {
  DemoReservationReads(this._b);

  final DemoReservationBook _b;

  Reservation? byId(String reservationId) =>
      _b.reservations.where((r) => r.id == reservationId).firstOrNull;

  List<Reservation> allForExport(String workspaceId) =>
      [..._b.reservations.where((r) => r.workspaceId == workspaceId)]
        ..sort((a, b) => a.startsAt.compareTo(b.startsAt));

  List<Reservation> window(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) {
    if (_b.failWindowReads) throw StateError('the window read failed');
    _sweepDayEnd(workspaceId);
    return _b.reservations
        .where(
          (r) =>
              r.workspaceId == workspaceId &&
              r.startsAt.isBefore(to) &&
              from.isBefore(r.endsAt),
        )
        .toList()
      ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
  }

  /// sweep_day_end (0075), when the workspace's flag is on.
  void _sweepDayEnd(String workspaceId) {
    if (!_b.autoCheckInOut) return;
    final all = _b.reservations;
    for (var i = 0; i < all.length; i++) {
      final swept = all[i].workspaceId == workspaceId
          ? demoSweptAtDayEnd(all[i], kTestNow)
          : null;
      if (swept != null) all[i] = swept;
    }
  }

  /// #1855 -- whether the request [requestId] committed in [workspaceId], and the booking it made.
  RequestOutcome outcome(String workspaceId, String requestId) {
    _b.outcomeCalls++;
    final claim = _b.claims[requestId];
    final reservation = claim == null
        ? null
        : _b.reservations.where((r) => r.id == claim.reservationId).firstOrNull;
    if (claim == null || reservation?.workspaceId != workspaceId) {
      return const RequestOutcome(status: RequestOutcomeStatus.absent);
    }
    return RequestOutcome(
      status: RequestOutcomeStatus.committed,
      reservationId: claim.reservationId,
      reservationStatus: reservation!.status.name,
    );
  }
}
