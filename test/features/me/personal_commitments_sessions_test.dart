// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- a confirmed class and a waiting one beside a place booking, through the one seam of Me: only the class the
// person holds a place in is a commitment, its check-in is the host's answer, equal record ids on two installations
// stay apart, a host that fails keeps its state beside the healthy one, and a host of an older release (no sessions to
// read) is not a failure.
import 'package:deskilo/core/data/host_composition.dart';
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/features/me/application/personal_commitments.dart';
import 'package:deskilo/features/me/application/personal_overview.dart';
import 'package:deskilo/features/me/domain/personal_commitment.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/my_reservations_composition.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 12, 10, 9);
const _a = MyReservationsSource(installationId: 'inst-a', workspaceIds: ['ws-studio'], labels: ['Studio']);
const _b = MyReservationsSource(installationId: 'inst-b', workspaceIds: ['ws-cowork'], labels: ['Cowork']);

MySessionItem _class(
  String id,
  DateTime start, {
  SessionBookingState state = SessionBookingState.booked,
  bool checkIn = false,
  String workspace = 'ws-studio',
}) => MySessionItem(
  id: id,
  workspaceId: workspace,
  workspaceName: 'Studio',
  sessionId: 'session-$id',
  serviceId: 'service-yoga',
  serviceName: 'Yoga Flow',
  practitionerName: 'Dalia Okafor',
  roomName: 'Studio A',
  startsAt: start,
  endsAt: start.add(const Duration(hours: 1)),
  state: state,
  stateWire: state.wire,
  canCheckIn: checkIn,
  waitingPosition: state == SessionBookingState.waiting ? 1 : null,
  cancelDeadline: start.subtract(const Duration(hours: 12)),
);

MyReservationItem _desk(String id, DateTime start) => MyReservationItem(
  id: id,
  workspaceId: 'ws-cowork',
  workspaceName: 'Cowork',
  placeKind: MyReservationPlaceKind.desk,
  placeId: 'desk-$id',
  placeLabel: 'Desk $id',
  startsAt: start,
  endsAt: start.add(const Duration(hours: 2)),
  status: ReservationStatus.reserved,
  checkedInAt: null,
  checkedOutAt: null,
);

MyReservationsComposition _places(List<MyReservationItem> items, {bool failed = false}) => MyReservationsComposition([
  MyReservationsSlot.firstPage(_a, const MyReservationsPage(source: 'inst-a', items: [], next: null, hasMore: false)),
  if (failed)
    MyReservationsSlot.failed(_b, StateError('down'))
  else
    MyReservationsSlot.firstPage(_b, MyReservationsPage(source: 'inst-b', items: items, next: null, hasMore: false)),
]);

MySessionsComposition _sessions(List<MySessionItem> items, {Object? bFailure}) => MySessionsComposition([
  HostSlot.firstPage(_a, MySessionsPage(items: items, next: null, hasMore: false)),
  if (bFailure != null)
    HostSlot.failed(_b, bFailure)
  else
    HostSlot.firstPage(_b, const MySessionsPage(items: [], next: null, hasMore: false)),
]);

void main() {
  test('#3637 an appointment, as its host names its origin, is an appointment commitment; a host before 1187 names none',
      () {
    final row = {
      'id': 'b9', 'workspace_id': 'ws-studio', 'workspace_name': 'Studio', 'session_id': 's9', 'service_id': 'svc-massage',
      'service_name': 'Massage', 'practitioner_name': 'Léa', 'room_name': 'Cabine', 'state': 'booked',
      'starts_at': _now.add(const Duration(hours: 3)).toIso8601String(),
      'ends_at': _now.add(const Duration(hours: 4)).toIso8601String(), 'can_check_in': false,
    };
    final appointment = MySessionItem.fromJson({...row, 'origin': 'appointment'}, context: 'test');
    final c = commitmentOfSession(appointment, now: _now)!;
    expect(c.kind, CommitmentKind.appointment);
    expect(c.ofSession, isTrue, reason: 'checked in and detailed as a session is');
    expect(commitmentOfSession(MySessionItem.fromJson(row, context: 'test'), now: _now)!.kind, CommitmentKind.session);
  });

  test('a class the person holds a place in is a session commitment, with the host\'s check-in and deadline', () {
    final c = commitmentOfSession(_class('b1', _now.add(const Duration(hours: 3)), checkIn: true), now: _now, source: 'inst-a')!;
    expect(c.kind, CommitmentKind.session);
    expect(c.state, CommitmentState.upcoming);
    expect(c.canCheckIn, isTrue);
    expect(c.label, 'Yoga Flow');
    expect(c.givenBy, 'Dalia Okafor');
    expect(c.cancelDeadline, _now.subtract(const Duration(hours: 9)));
    expect(c.source, 'inst-a');
  });

  test('a waiting place, an offer, a cancelled booking and an unknown state are no commitment', () {
    for (final state in [
      SessionBookingState.waiting,
      SessionBookingState.offered,
      SessionBookingState.cancelled,
      SessionBookingState.unknown,
    ]) {
      expect(commitmentOfSession(_class('b', _now.add(const Duration(hours: 1)), state: state), now: _now), isNull,
          reason: state.name);
    }
  });

  test('Next up is the earliest of the class and the desk; a waiting class never takes it', () {
    final places = _places([_desk('d1', _now.add(const Duration(hours: 5)))]);
    final next = nextCommitmentOf(
      places,
      _now,
      sessions: _sessions([
        _class('w1', _now.add(const Duration(hours: 1)), state: SessionBookingState.waiting),
        _class('b2', _now.add(const Duration(hours: 2))),
      ]),
    );
    expect(next.commitment?.id, 'b2');
    expect(next.commitment?.kind, CommitmentKind.session);
    expect(next.complete, isTrue);
    expect(nextCommitmentOf(places, _now).commitment?.id, 'd1', reason: 'the place journey is unchanged');
  });

  test('equal record ids on two installations stay apart: each row keeps its host', () {
    final composition = MySessionsComposition([
      HostSlot.firstPage(_a, MySessionsPage(items: [_class('same', _now.add(const Duration(hours: 1)))], next: null, hasMore: false)),
      HostSlot.firstPage(
        _b,
        MySessionsPage(
          items: [_class('same', _now.add(const Duration(hours: 2)), workspace: 'ws-cowork')],
          next: null,
          hasMore: false,
        ),
      ),
    ]);
    expect([for (final e in composition.visible) '${e.source}/${e.item.id}'], ['inst-a/same', 'inst-b/same']);
  });

  test('a host whose sessions failed keeps its state beside the healthy one, named once with its places', () {
    final next = nextCommitmentOf(
      _places(const [], failed: true),
      _now,
      sessions: _sessions([_class('b1', _now.add(const Duration(hours: 1)))], bFailure: StateError('down')),
    );
    expect(next.commitment?.id, 'b1');
    expect(next.complete, isFalse);
    expect([for (final f in next.failed) f.sourceId], ['inst-b']);
  });

  test('a host of an older release supplies no sessions: neither a failure nor zero of a failed read', () {
    final next = nextCommitmentOf(
      _places([_desk('d1', _now.add(const Duration(hours: 5)))]),
      _now,
      sessions: _sessions(const [], bFailure: const HostReadRefused(HostReadFailure.unsupported)),
    );
    expect(next.failed, isEmpty);
    expect(next.complete, isTrue);
    expect(next.commitment?.id, 'd1');
  });
}
