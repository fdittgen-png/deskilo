// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The booking of a place an event of a project is made of, on the Demo by the rules of the server's `project_booking_times`
// and `project_entry_booking`: which booking may become one, what is taken from it, and what a reader is told of it.
import 'dart:convert';

import '../../../features/events/domain/workspace_event.dart';
import '../../../features/reservations/domain/reservation.dart';
import '../../../features/workspace/domain/workspace_permission.dart';
import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../demo_fixture.dart';
import '../demo_spaces.dart';
import '../routing/demo_viewer.dart';
import 'demo_project_invoice.dart' show DemoProjectRow;
import 'demo_project_team.dart';

/// The bookings of the business [workspaceId] of [visit], asked for by who looks through [viewer].
class DemoProjectBookings {
  const DemoProjectBookings({required this.visit, required this.workspaceId, required this.viewer, required this.dayOf});

  final DemoFixture? visit;
  final String workspaceId;
  final DemoViewer? viewer;

  /// The day a moment falls on in the business, `yyyy-mm-dd`.
  final String Function(DateTime at) dayOf;

  /// Whether the person looks after everybody's bookings; without a viewer whoever asks does.
  bool get _manages => viewer?.permissions.contains(WorkspacePermission.manageReservations) ?? true;

  /// The booking [id] of the business; null for one it does not have.
  Reservation? _find(Object? id) => visit?.space(DemoSpaceKey.of(workspaceId)).reservations.reservations
      .where((r) => r.workspaceId == workspaceId && r.id == id)
      .firstOrNull;

  /// What an event takes from the booking [data] names: which one, its day, its hour and its length, and as `member` whose it
  /// is. Refused as the server refuses it.
  DemoProjectRow timesOf(DemoProjectRow data) {
    if (data['kind'] != 'Event') throw demoProjectRefused('reservation', 'unexpected');
    if (!(viewer?.booksPlaces ?? true)) throw demoBookingNotAllowed('feature');
    if (!_manages && !viewer!.permissions.contains(WorkspacePermission.makeReservations)) {
      throw demoBookingNotAllowed('right');
    }
    final r = _find(data['reservation']);
    if (r == null) throw demoProjectRefused('reservation', 'unknown');
    if (!_manages && r.memberId != viewer!.memberId) throw demoBookingNotAllowed('booking');
    if (r.status == ReservationStatus.cancelled || r.status == ReservationStatus.released) {
      throw demoProjectRefused('reservation', 'cancelled');
    }
    if (visit!.space(DemoSpaceKey.of(workspaceId)).events.events.any(
      (e) => e.reservationId == r.id && e.action == EventAction.created && e.status == EventStatus.pending,
    )) {
      throw demoProjectRefused('reservation', 'undecided');
    }
    return {
      'reservation': r.id,
      'member': r.memberId,
      'day': dayOf(r.startsAt),
      'at_time': r.startsAt.toUtc().toIso8601String(),
      'minutes': r.endsAt.difference(r.startsAt).inMinutes,
    };
  }

  /// What a reader is told of the booking the entry [e] was made of: which one it is only to its member and to who looks after
  /// the bookings. Empty for an entry without one.
  DemoProjectRow shownOn(DemoProjectRow e) {
    final r = _find(e['reservation']);
    if (r == null) return const {};
    final at = DateTime.parse('${e['at_time']}'), minutes = e['minutes']! as int;
    return {
      'booking': {
        'state': reservationStatusToDb(r.status),
        'moved': !r.startsAt.isAtSameMomentAs(at) || !r.endsAt.isAtSameMomentAs(at.add(Duration(minutes: minutes))),
        if (_manages || r.memberId == viewer!.memberId) 'id': r.id,
      },
    };
  }
}

/// Whether the booking [data] names stands on its project among [entries] already.
bool demoBookedOn(List<DemoProjectRow> entries, DemoProjectRow data) =>
    entries.any((e) => e['project'] == data['project'] && e['reservation'] == data['reservation']);

/// The server's refusal of a person who may not make an event of a booking, for [reason].
Refusal demoBookingNotAllowed(String reason) =>
    Refusal(code: DkCode.dkn01, message: 'not allowed to use the booking', details: jsonEncode({'reason': reason}));
