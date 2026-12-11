// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2553 C1 — the Demo's own-reservations read answers like a workspace
// host: the acting member's bookings of both spaces of the one fixture
// installation that overlap the window, nobody else's, in start order,
// paged by a keyset cursor without a duplicate or a gap.
import 'package:deskilo/core/demo/data/my_reservations_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_routing.dart';
import 'package:deskilo/core/demo/seed/demo_london_seed.dart';
import 'package:deskilo/core/demo/seed/demo_new_york_seed.dart';
import 'package:deskilo/core/demo/seed/demo_second_space_seed.dart';
import 'package:deskilo/core/demo/seed/demo_trade_city_seed.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/until_true.dart';

const _demo = MyReservationsSource(installationId: kDemoInstallationId, workspaceIds: [], hostedHere: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  MyReservationsQuery wide(DemoFixture fixture, {MyReservationsDirection? direction}) =>
      MyReservationsQuery(
        from: fixture.seededAt.subtract(const Duration(days: 400)),
        to: fixture.seededAt.add(const Duration(days: 400)),
        direction: direction ?? MyReservationsDirection.ascending,
      );

  /// The rows a host would answer: the member's own, overlapping the window.
  List<Reservation> own(Iterable<Reservation> rows, String member, MyReservationsQuery q) => [
        for (final r in rows)
          if (r.memberId == member && r.startsAt.isBefore(q.to) && r.endsAt.isAfter(q.from)) r,
      ]..sort((a, b) {
          final byStart = a.startsAt.compareTo(b.startsAt);
          return byStart != 0 ? byStart : a.id.compareTo(b.id);
        });

  test('the scope answers the acting member\'s bookings of all spaces, nobody else\'s', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);

    final query = wide(fixture);
    final page = await container.read(myReservationsRepositoryProvider).page(_demo, query);
    // Both spaces' own rows, merged the way one host orders them.
    final expected = own([
      ...fixture.reservations.reservations.where((r) => r.memberId == fixture.activeMemberId),
      ...fixture.secondSpace.reservations.reservations
          .where((r) => r.memberId == fixture.secondSpace.reservations.myMemberId),
      ...fixture.london.reservations.reservations,
      ...fixture.newYork.reservations.reservations,
      ...fixture.zurich.reservations.reservations,
      ...fixture.milan.reservations.reservations,
    ], fixture.activeMemberId, query);
    expect(page.items, isNotEmpty, reason: 'the demo persona has bookings');
    expect(page.items.map((i) => i.id).toList(), expected.take(50).map((r) => r.id).toList(),
        reason: 'exactly the acting member\'s rows, in start order, one page of the registry\'s size');
    expect(page.hasMore, expected.length > 50);
    expect(expected.map((r) => r.workspaceId).toSet(),
        containsAll([demoSecondSpaceId, demoLondonSpaceId, demoNewYorkSpaceId, demoZurichSpaceId, demoMilanSpaceId]),
        reason: 'all six spaces of the one installation are read');
    expect(page.items.every((i) => i.placeLabel.isNotEmpty), isTrue,
        reason: 'the plan names every booked place');
  });

  test('pages walk the keyset forward and backward without a duplicate or a gap', () async {
    final fixture = DemoFixture.build();
    final repository = DemoMyReservationsRepository(
      installationId: 'demo',
      pageSize: 2,
      spaces: [(floorPlan: fixture.floorPlan, reservations: fixture.reservations)],
      workspaceName: (id) => id,
    );
    final all = own(fixture.reservations.reservations, fixture.activeMemberId, wide(fixture))
        .map((r) => r.id)
        .toList();
    expect(all.length, greaterThan(2), reason: 'enough rows to page');

    Future<List<String>> walk(MyReservationsDirection direction) async {
      final ids = <String>[];
      var query = wide(fixture, direction: direction);
      while (true) {
        final page = await repository.page(const MyReservationsSource(installationId: 'demo', workspaceIds: []), query);
        expect(page.items.length, lessThanOrEqualTo(2));
        expect(page.source, 'demo');
        ids.addAll(page.items.map((i) => i.id));
        final next = page.next;
        if (!page.hasMore || next == null) return ids;
        query = query.continuedAfter(next);
      }
    }

    final forward = await walk(MyReservationsDirection.ascending);
    expect(forward, all);
    expect(forward.toSet().length, forward.length, reason: 'no duplicate');
    final backward = await walk(MyReservationsDirection.descending);
    expect(backward, all.reversed.toList());
  });

  test('#2553 C2: the persona\'s personal home names the one fixture host, read with its zones',
      () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);

    // Signed in as the persona first, as the app is when the view opens.
    final auth = container.listen(authStateProvider, (_, _) {});
    addTearDown(auth.close);
    final listened = container.listen(myReservationsSourcesProvider, (_, _) {});
    addTearDown(listened.close);
    await untilTrue(() => container.read(authStateProvider).value != null,
        reason: 'the persona is signed in');
    expect(container.read(authStateProvider).value, isNotNull);
    final sources = await container.read(myReservationsSourcesProvider.future);
    expect(sources.map((s) => s.installationId), [kDemoInstallationId],
        reason: 'both spaces live on the one fictional installation');
    expect(sources.single.workspaceIds, containsAll([fixture.workspaces.workspaces.first.id, demoSecondSpaceId, demoLondonSpaceId, demoNewYorkSpaceId, demoZurichSpaceId, demoMilanSpaceId]));

    final page = await container
        .read(myReservationsRepositoryProvider)
        .page(sources.single, wide(fixture));
    expect(page.items, isNotEmpty);
    for (final item in page.items) {
      expect(page.zones[item.workspaceId], isNotNull,
          reason: 'every booked space names its own zone');
    }
  });

  test('#2553 C3: View, Cancel and Check in act on the fixture space that holds the booking; '
      'another host cannot be reached', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    final actions = container.read(myReservationActionsProvider);
    final booked = fixture.reservations.reservations.firstWhere(
      (r) => r.memberId == fixture.activeMemberId && r.status == ReservationStatus.reserved,
    );
    final page = await container
        .read(myReservationsRepositoryProvider)
        .page(_demo, MyReservationsQuery(from: booked.startsAt, to: booked.endsAt));
    final open = page.items.firstWhere((i) => i.id == booked.id);

    await actions.cancel(_demo, open);
    final cancelled = await actions.view(_demo, open);
    expect(cancelled.status, ReservationStatus.cancelled);
    final row = [
      ...fixture.reservations.reservations,
      ...fixture.secondSpace.reservations.reservations,
    ].firstWhere((r) => r.id == open.id);
    expect(row.status, ReservationStatus.cancelled, reason: 'the fixture space holds the change');

    const elsewhere = MyReservationsSource(installationId: 'inst-other', workspaceIds: []);
    await expectLater(
      actions.checkIn(elsewhere, open),
      throwsA(isA<MyReservationsRefused>()
          .having((e) => e.failure, 'failure', MyReservationsFailure.hostUnavailable)),
    );
  });
}
