// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 2 -- the reader of `my_sessions_page_v1`: a confirmed class and a waiting one each in their own state, the
// host's check-in taken as said, a state of a later host kept readable with nothing offered, and a page of another
// version or shape refused.
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _row(String id, String state, {bool checkIn = false, int? position}) => {
  'id': id,
  'workspace_id': 'ws-studio',
  'workspace_name': 'Studio Brighton',
  'session_id': 'session-$id',
  'service_id': 'service-yoga',
  'service_name': 'Yoga Flow',
  'practitioner_name': 'Dalia Okafor',
  'room_name': 'Studio A',
  'starts_at': '2026-12-11T18:00:00Z',
  'ends_at': '2026-12-11T19:00:00Z',
  'state': state,
  'waiting_position': position,
  'offered_until': null,
  'cancel_deadline': '2026-12-11T06:00:00Z',
  'can_check_in': checkIn,
};

Map<String, Object?> _page(List<Object?> items, {bool hasMore = false, Object? next, int version = 1}) => {
  'schema_version': version,
  'items': items,
  'has_more': hasMore,
  'next': next,
};

void main() {
  test('a confirmed class and a waiting one are each read in their own state', () {
    final page = MySessionsPage.decode(_page([_row('b1', 'booked', checkIn: true), _row('b2', 'waiting', position: 2)]));
    final [booked, waiting] = page.items;
    expect(booked.state, SessionBookingState.booked);
    expect(booked.state.confirmed, isTrue);
    expect(booked.canCheckIn, isTrue);
    expect(booked.cancelDeadline, DateTime.utc(2026, 12, 11, 6));
    expect(waiting.state.waits, isTrue);
    expect(waiting.state.confirmed, isFalse);
    expect(waiting.waitingPosition, 2);
    expect(page.hasMore, isFalse);
    expect(page.next, isNull);
  });

  test('a state of a later host stays a readable row that offers nothing, whatever the host says', () {
    final [row] = MySessionsPage.decode(_page([_row('b3', 'moved_online', checkIn: true)])).items;
    expect(row.state, SessionBookingState.unknown);
    expect(row.stateWire, 'moved_online');
    expect(row.canCheckIn, isFalse);
    expect(row.state.confirmed || row.state.waits, isFalse);
  });

  test('a further page continues from the cursor the host names', () {
    final page = MySessionsPage.decode(_page(
      [_row('b1', 'booked')],
      hasMore: true,
      next: {'after_start': '2026-12-11T18:00:00Z', 'after_id': 'b1'},
    ));
    expect(page.next, HostCursor(afterStart: DateTime.utc(2026, 12, 11, 18), afterId: 'b1'));
  });

  test('a page of another version is refused as incompatible, and a broken one as its shape', () {
    expect(
      () => MySessionsPage.decode(_page(const [], version: 2)),
      throwsA(isA<HostReadRefused>().having((e) => e.failure, 'failure', HostReadFailure.incompatible)),
    );
    expect(() => MySessionsPage.decode(_page(const [], hasMore: true)), throwsA(isA<JsonShapeException>()));
  });
}
