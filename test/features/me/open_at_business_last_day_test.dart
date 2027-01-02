// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the question before leaving names the day of the last booking that was found, not the end of the period searched.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/features/me/providers/me_money_ports.dart';
import 'package:deskilo/features/me/providers/open_at_business_provider.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/my_reservations_providers.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2027, 1, 2, 10);
const _source = MyReservationsSource(installationId: 'here', workspaceIds: ['ws'], hostedHere: true);

/// One booking [days] from now.
class _Booking extends Fake implements MyReservationItem {
  _Booking(this.days);

  final int days;

  @override
  String get id => 'booking-$days';
  @override
  String get workspaceId => 'ws';
  @override
  DateTime get startsAt => _now.add(Duration(days: days));
  @override
  DateTime get endsAt => startsAt.add(const Duration(hours: 1));
  @override
  ReservationStatus get status => ReservationStatus.reserved;
}

/// A host that answers the bookings on [days].
class _Bookings extends Fake implements MyReservationsRepository {
  _Bookings(this.days);

  final List<int> days;

  @override
  Future<MyReservationsPage> page(MyReservationsSource source, MyReservationsQuery query) async =>
      MyReservationsPage(source: source, items: [for (final d in days) _Booking(d)], next: null, hasMore: false);
}

/// A host that holds no class of the person.
class _NoClasses extends Fake implements MySessionsRepository {
  @override
  Future<MySessionsPage> page(PersonalSource source, HostQuery query) async =>
      const MySessionsPage(items: [], next: null, hasMore: false);
}

/// The number of bookings and the day that are said for bookings [daysAhead] from now.
Future<(int?, DateTime?)> _open(List<int> daysAhead) async {
  final demo = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
  addTearDown(demo.dispose);
  final limits = await demo.read(myReservationsLimitsProvider.future);
  final container = ProviderContainer(overrides: [
    nowOfProvider.overrideWithValue((_) => _now),
    myReservationsLimitsProvider.overrideWith((ref) async => limits),
    myReservationsSourcesProvider.overrideWith((ref) async => const [_source]),
    myReservationsRepositoryProvider.overrideWithValue(_Bookings(daysAhead)),
    mySessionsRepositoryProvider.overrideWithValue(_NoClasses()),
    openInvoicesAtProvider.overrideWithValue((_) async => 0),
  ]);
  addTearDown(container.dispose);
  final open = await container.read(openAtBusinessProvider('ws').future);
  return (open.places?.count, open.until);
}

void main() {
  test('the last of the bookings found is the day that is said', () async {
    final (count, until) = await _open([20, 25, 22]);
    expect((count, until?.year, until?.month, until?.day), (3, 2027, 1, 27));
  });

  test('where nothing is booked the end of the period is said', () async {
    final (count, until) = await _open([]);
    expect(count, 0);
    expect(until?.isAfter(DateTime(2027, 1, 27)), isTrue);
  });
}
