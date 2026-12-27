// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The passes and bookings of a person with two joined records: both records' rows, in the order one record has.
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart' show RosterPlaceState;
import 'package:deskilo/features/sessions/presentation/session_customer_pane.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_desk_customer_providers.dart';
import 'package:deskilo/features/sessions/providers/session_holding_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_core_providers.dart' show joinedRecordsProvider;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// What each record has by itself, the latest first: a has the rows of the even days, b those of the odd ones.
const _days = {'a': [8, 6, 4], 'b': [7, 5, 3], 'c': [2]};

/// The bookings of [_days], each made on its day.
class _Bookings extends Fake implements SessionBookingPort {
  @override
  Future<List<MySessionBooking>> bookingsOf(String workspaceId, String memberId) async => [
    for (final d in _days[memberId]!)
      MySessionBooking(id: '$d', sessionId: 's$d', state: SessionBookingState.booked, bookedAt: DateTime.utc(2026, 12, d)),
  ];
}

/// The same bookings as the desk reads them, each class on its day.
class _Desk extends Fake implements DeskCustomersPort {
  @override
  Future<List<DeskCustomerBooking>> bookingsOf(String workspaceId, String memberId) async => [
    for (final d in _days[memberId]!)
      DeskCustomerBooking(id: '$d', startsAt: DateTime.utc(2026, 12, d), service: 'Yoga', state: RosterPlaceState.booked),
  ];
}

/// A pass and a subscription for each of [_days], from that day.
class _Holdings extends Fake implements SessionHoldingsPort {
  @override
  Future<SessionHoldings> holdingsOf(String workspaceId, String memberId) async => SessionHoldings(
    entitlements: [
      for (final d in _days[memberId]!)
        ?HeldEntitlement.fromRow({'id': '$d', 'product': {'name': 'Pass', 'kind': 'session_pass'}, 'valid_from': _on(d), 'state': 'active'}),
    ],
    subscriptions: [
      for (final d in _days[memberId]!)
        ?HeldSubscription.fromRow({'id': '$d', 'product': {'name': 'Abo'}, 'start_date': _on(d), 'state': 'active'}),
    ],
  );

  /// The day [d] as the server writes it.
  String _on(int d) => '2026-12-0$d';
}

void main() {
  /// A business where b went into a, and c stands alone.
  ProviderContainer business() {
    final container = ProviderContainer(overrides: [
      joinedRecordsProvider.overrideWith((ref) async => const JoinedRecords({'b': 'a'})),
      sessionBookingPortProvider.overrideWithValue(_Bookings()),
      deskCustomersPortProvider.overrideWithValue(_Desk()),
      sessionHoldingsPortProvider.overrideWithValue(_Holdings()),
    ]);
    addTearDown(container.dispose);
    return container;
  }

  const both = ['8', '7', '6', '5', '4', '3'];

  test('my bookings: those of both records, the last booked first', () async {
    final read = await business().read(memberSessionBookingsProvider((workspaceId: 'w', memberId: 'a')).future);
    expect([for (final b in read) b.id], both);
  });

  test('the bookings at the desk: those of both records, the latest class first', () async {
    final read = await business().read(deskCustomerBookingsProvider((workspaceId: 'w', memberId: 'a')).future);
    expect([for (final b in read) b.id], both);
  });

  test('passes and subscriptions: those of both records, the latest start first', () async {
    final read = await business().read(memberSessionHoldingsProvider((workspaceId: 'w', memberId: 'a')).future);
    expect([for (final e in read.entitlements) e.id], both);
    expect([for (final s in read.subscriptions) s.id], both);
  });

  test('a record of its own has its own rows alone', () async {
    final read = await business().read(memberSessionBookingsProvider((workspaceId: 'w', memberId: 'c')).future);
    expect([for (final b in read) b.id], ['2']);
  });
}
