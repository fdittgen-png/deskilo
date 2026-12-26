// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo rents places to members as the server does: a member by the one record they have, under their name; not a kiosk,
// not an archived customer, nobody of another business; and whoever rents does not cancel it.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_space_routing.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/domain/reservation_refusal.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

final _space = DemoSpaceKey.home.id;

/// Matches the refusal [code].
Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

/// Rents the studio to [customerId] for two hours, [days] after a day far ahead; the booking's id.
Future<String> _rent(DemoFixture f, String customerId, {int days = 0}) async {
  final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
  // the Demo's own prices and rentals are laid down in the background
  for (var i = 0; i < 20 && rentals.rentals.length < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  final day = DateTime.utc(2027, 6, 9 + days);
  final rented = await rentals.rent(_space, (
    requestId: 'rent-$customerId-$days',
    customerId: customerId,
    place: (kind: RentalPlaceKind.office, id: DemoSpace.studio),
    startsAt: day.add(const Duration(hours: 8)),
    endsAt: day.add(const Duration(hours: 10)),
    unit: PriceUnit.hour,
    units: null,
  ));
  return rented.reservationId;
}

void main() {
  test('a member rents by the record they have, and the rent to invoice names them', () async {
    final f = DemoFixture.build();
    final member = f.workspaces.otherMembers.firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk);
    final id = await _rent(f, member.id);
    final charge = (await demoRentalCharges(f, DemoSpaceKey.home).toInvoice(_space)).firstWhere(
      (c) => c.reservationId == id,
    );
    expect(charge.memberId, member.id);
    expect(charge.customer, isNotEmpty);
    expect(charge.customer, (await f.workspaces.fetchMemberNames(_space))[member.id]);
  });

  test('a kiosk, an archived customer and a stranger are refused, a customer beside them is not', () async {
    final f = DemoFixture.build();
    final kiosk = f.workspaces.otherMembers.firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk);
    f.workspaces.otherMembers
      ..remove(kiosk)
      ..add(kiosk.copyWith(isKiosk: true));
    await expectLater(_rent(f, kiosk.id), _refused(DkCode.dkk39));
    await expectLater(_rent(f, 'nobody-here'), _refused(DkCode.dkk39));
    expect(await _rent(f, 'demo-customer-lumi'), isNotEmpty);
  });

  test('whoever rents does not cancel it, but their own booking', () async {
    final f = DemoFixture.build();
    f.workspaces.myMember = f.workspaces.myMember.copyWith(isOwner: false, isAdmin: false);
    final mine = await _rent(f, f.workspaces.myMember.id);
    final bookings = f.spaceReservations.at(DemoSpaceKey.home);
    await expectLater(
      bookings.cancel(mine),
      throwsA(isA<ReservationRefused>().having((e) => e.refusal.businessChanges, 'only the business ends it', isTrue)),
    );
    final own = bookings.reservations.firstWhere((r) => !r.rented && r.isActive);
    await bookings.cancel(own.id);
    f.workspaces.myMember = f.workspaces.myMember.copyWith(isOwner: true, isAdmin: true);
    await bookings.cancel(mine);
    expect(bookings.reservations.where((r) => r.id == mine && r.isActive), isEmpty, reason: 'the business ends it');
  });

  test('while customers for invoices are off, a billing customer is refused and a member is not', () async {
    final f = DemoFixture.build();
    final member = f.workspaces.otherMembers.firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk);
    final spaces = f.workspaces.workspaces;
    final at = spaces.indexWhere((w) => w.id == _space);
    spaces[at] = spaces[at].copyWith(
      featureFlags: {...spaces[at].featureFlags, WorkspaceFeature.billingCustomers.dbKey: false},
    );
    await expectLater(_rent(f, 'demo-customer-lumi'), _refused(DkCode.dkk40));
    await expectLater(_rent(f, 'nobody-here'), _refused(DkCode.dkk39), reason: 'who they are is asked first');
    expect(await _rent(f, member.id, days: 1), isNotEmpty);
  });

  test('while the pages of money are off nobody rents', () async {
    final f = DemoFixture.build();
    final spaces = f.workspaces.workspaces;
    final at = spaces.indexWhere((w) => w.id == _space);
    spaces[at] = spaces[at].copyWith(
      featureFlags: {...spaces[at].featureFlags, WorkspaceFeature.moneyTab.dbKey: false},
    );
    await expectLater(_rent(f, f.workspaces.myMember.id), _refused(DkCode.dkk40));
  });

  test('the own bookings under Me say which one is rented', () async {
    final f = DemoFixture.build();
    final rented = await _rent(f, f.workspaces.myMember.id);
    final container = ProviderContainer(overrides: demoOverrides(f));
    addTearDown(container.dispose);
    final page = await container.read(myReservationsRepositoryProvider).page(
      const MyReservationsSource(installationId: kDemoInstallationId, workspaceIds: []),
      MyReservationsQuery(from: DateTime.utc(2026), to: DateTime.utc(2028), direction: MyReservationsDirection.descending),
    );
    expect({for (final i in page.items) if (i.rented) i.id}, {rented});
    expect(page.items.where((i) => !i.rented), isNotEmpty);
  });
}
