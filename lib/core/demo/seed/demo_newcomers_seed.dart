// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3674 — the two customers of the reference business who joined last
// month, so "Invoice the month" has a month to invoice:
//  * Studio Nord, a business customer the owner manages, with no postal
//    address on file: its invoice needs a fix, and adding the address on
//    its member page clears it. Its half subscription started this month,
//    and the run could not issue that invoice for the same reason;
//  * Farid Haddad, who prepaid the space's 5-day pack and paid it, then
//    released it: the pack is credited back, so his month derives negative
//    and its invoice is a credit note the business pays out.
// #4860 — every charge is a tariff the space holds, at its price: the pack
// is the package /billing lists, a half day of the meeting room is the
// room's own half-day price (0057, set on the plan).
// Beside them Iris Moreau, who took the half plan for one month and left on
// the 18th of it: her one month is still to invoice, at the plan of its first
// day, and no month after it. She is a private customer the owner manages,
// with her address on file, so nothing stops her invoice. She booked nothing.
// None of them has an earlier month, a payment of the month, a reminder or a
// receivable until the month is invoiced.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../features/money/domain/statement.dart';
import '../../../features/reservations/domain/reservation.dart';
import '../../../features/workspace/domain/member.dart';
import '../../time/clock.dart' show FixedClock;
import '../data/demo_member_months.dart';
import '../data/demo_money.dart';
import '../data/floor_plan_repository.dart';
import '../data/money/demo_issuing.dart';
import '../data/reservation_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_clock.dart';
import 'demo_course_features.dart' show PersonalInfo;
import 'demo_flags.dart' show demoInvoicesByItself;
import 'demo_space_seed.dart';

/// The business customer whose invoice needs a fix.
@visibleForTesting
const demoStudioNord = 'member-6';

/// The newcomer whose month is a credit note.
@visibleForTesting
const demoFaridHaddad = 'member-7';

/// Who left last month and still owes that month.
@visibleForTesting
const demoIrisMoreau = 'member-8';

/// The day of last month that was her last one as a member.
@visibleForTesting
const demoIrisLastDay = 18;

/// The package Farid bought, paid and then had credited back when he
/// released it: the space's 5-day pack, as /billing lists it.
@visibleForTesting
const demoReleasedPack = demoDayPack;

/// The tariffs the newcomers are charged at, each its name and price.
typedef _Tariffs = ({
  ({String name, int cents}) room,
  ({String name, int cents}) pack,
});

String _period(DateTime d) => yearMonth(d.year, d.month);

/// The two newcomers and who left again: their memberships, their month's bookings and what
/// they were charged and paid. Seeded after the history, which has no month
/// of theirs.
void seedDemoNewcomers(
  FakeWorkspaceRepository workspaces,
  DemoMoney money,
  FakeReservationRepository reservations,
  FakeFloorPlanRepository plan,
  DateTime now,
) {
  _people(workspaces, now);
  _bookings(reservations, now);
  final room = plan.offices.firstWhere((o) => o.id == DemoSpace.meetingRoom);
  final pack = money.packages.firstWhere((p) => p.id == demoReleasedPack.id);
  _runs(money, workspaces);
  _money(
    money,
    workspaces,
    (
      room: (name: room.name, cents: room.priceCents),
      pack: (name: pack.name, cents: pack.priceCents),
    ),
    now,
  );
}

void _people(FakeWorkspaceRepository workspaces, DateTime now) {
  // whoever leaves during the visit leaves on the Demo's day
  workspaces.termClock = FixedClock(now);
  final joined = DateTime(now.year, now.month - 1, 2);
  const nord = PersonalInfo(company: 'Studio Nord');
  final iris = PersonalInfo(
    firstName: 'Iris',
    lastName: 'Moreau',
    street: '6 impasse des Cerisiers',
    postalCode: '34120',
    city: 'Pézenas',
    countryCode: workspaces.workspaces.first.countryCode,
  );
  workspaces.otherMembers.addAll([
    Member(
      id: demoStudioNord,
      workspaceId: 'ws-1',
      userId: '',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.active,
      subscriptionPct: 50,
      customerCapacity: 'business',
      joinedAt: joined,
      managedIdentity: nord,
      managedName: 'Studio Nord',
    ),
    Member(
      id: demoFaridHaddad,
      workspaceId: 'ws-1',
      userId: 'user-7',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.active,
      subscriptionPct: 0,
      joinedAt: joined,
    ),
    Member(
      id: demoIrisMoreau,
      workspaceId: 'ws-1',
      userId: '',
      isAdmin: false,
      isOwner: false,
      status: MemberStatus.exited,
      subscriptionPct: 50,
      joinedAt: joined,
      managedIdentity: iris,
      managedName: 'Iris Moreau',
    ),
  ]);
  workspaces.managedIdentities[demoIrisMoreau] = iris;
  workspaces.membersLeftOn[demoIrisMoreau] = DateTime(now.year, now.month - 1, demoIrisLastDay);
  workspaces.managedIdentities[demoStudioNord] = nord;
  workspaces.memberNames
    ..[demoIrisMoreau] = 'Iris Moreau'
    ..[demoStudioNord] = 'Studio Nord'
    ..[demoFaridHaddad] = 'Farid Haddad';
  workspaces.memberEmails[demoFaridHaddad] = 'farid.haddad@example.test';
}

/// Studio Nord's two meeting-room half days, and the one Farid booked with
/// his pack and released.
void _bookings(FakeReservationRepository reservations, DateTime now) {
  Reservation room(String id, String member, int day, int from, int to) {
    final start = demoAt(now.year, now.month - 1, day, from);
    return Reservation(
      id: id,
      workspaceId: 'ws-1',
      officeId: DemoSpace.meetingRoom,
      memberId: member,
      startsAt: start,
      endsAt: demoAt(now.year, now.month - 1, day, to),
      status: id == 'demo-farid-released'
          ? ReservationStatus.cancelled
          : ReservationStatus.completed,
      checkedInAt: id == 'demo-farid-released' ? null : start,
    );
  }

  reservations.reservations.addAll([
    room('demo-nord-room-1', demoStudioNord, 9, 9, 13),
    room('demo-nord-room-2', demoStudioNord, 23, 14, 18),
    room('demo-farid-released', demoFaridHaddad, 17, 9, 13),
  ]);
}

/// The runs that issue invoices by themselves: the last one took place this
/// morning and could not issue Studio Nord's subscription. The use of a month
/// is issued by hand here, which is what "Invoice the month" shows.
void _runs(DemoMoney money, FakeWorkspaceRepository workspaces) {
  final today = demoDateOf(money.clock());
  money.billingRules = money.billingRules.copyWith(usageAuto: false);
  money.billingRun
    ..source = (
      customers: () => [
        for (final m in [workspaces.myMember, ...workspaces.otherMembers])
          if (m.workspaceId == workspaces.workspaces.first.id && !m.isKiosk)
            (
              id: m.id,
              joinedAt: m.joinedAt,
              billable: (period, kind) => DemoMemberMonths(workspaces).billableIn(m.id, period, kind),
            ),
      ],
      name: (id) => workspaces.memberNames[id] ?? '',
      today: () => demoDateOf(money.clock()),
      issues: () => demoInvoicesByItself(workspaces.workspaces.first.featureFlags),
    )
    ..seedRefused(
      demoStudioNord,
      _period(today),
      const ['buyer_address'],
      ranAt: demoAt(today.year, today.month, today.day, 2),
    );
}

/// The newcomers' month: their own statement (no subscription), what they
/// were charged and paid, and what stops an invoice: the customer's own
/// details.
void _money(
  DemoMoney money,
  FakeWorkspaceRepository workspaces,
  _Tariffs tariffs,
  DateTime now,
) {
  final month = DateTime(now.year, now.month - 1);
  final period = _period(month);
  for (final id in [demoStudioNord, demoFaridHaddad]) {
    money.invoiceQueries.buyers.months['$id|$period'] = Statement(
      period: period,
      subscriptionPct: 0,
      feeCents: 0,
      includedHalfDays: 0,
      openDays: 0,
      usedHalfDays: 0,
      extraHalfDays: 0,
      overageCents: 0,
      creditsCents: 0,
      balanceCents: 0,
    );
  }
  LedgerEntry entry(
    String id,
    String member,
    LedgerKind kind,
    LedgerCategory category,
    int cents,
    String what,
    int day,
  ) {
    final on = DateTime(month.year, month.month, day);
    return LedgerEntry(
      id: id,
      memberId: member,
      kind: kind,
      category: category,
      amountCents: cents,
      description: what,
      period: period,
      createdAt: on,
      occurredOn: on,
    );
  }

  money.ledger.addAll([
    for (final (i, day) in [(1, 9), (2, 23)])
      entry(
        'demo-nord-room-$i',
        demoStudioNord,
        LedgerKind.charge,
        LedgerCategory.service,
        tariffs.room.cents,
        '${tariffs.room.name}, half day',
        day,
      ),
    entry(
      'demo-farid-pack',
      demoFaridHaddad,
      LedgerKind.charge,
      LedgerCategory.package,
      tariffs.pack.cents,
      tariffs.pack.name,
      3,
    ),
    entry(
      'demo-farid-pack-paid',
      demoFaridHaddad,
      LedgerKind.credit,
      LedgerCategory.payment,
      tariffs.pack.cents,
      'Card payment',
      3,
    ),
    entry(
      'demo-farid-pack-released',
      demoFaridHaddad,
      LedgerKind.credit,
      LedgerCategory.adjustment,
      tariffs.pack.cents,
      'Pack released, credited back',
      17,
    ),
  ]);
  // The buyer each issued invoice names: the member's name and, for a
  // customer the business manages, the address on its identity (#4833: the
  // one definition every Demo space uses).
  money.invoiceQueries.buyers
    ..of = demoMemberBuyer(workspaces)
    // As the server reads the buyer (invoice essentials): a business customer
    // needs a postal address.
    ..missing = (memberId) {
      final m = workspaces.memberOf(memberId);
      if (m == null || m.customerCapacity != 'business') return const [];
      final who = m.isManaged ? m.managedIdentity : PersonalInfo.empty;
      final noAddress = who.street.trim().isEmpty && who.city.trim().isEmpty;
      return noAddress ? const ['buyer_address'] : const [];
    };
  // #4833 -- and what every document it issues comes from: its own row and the persona acting.
  wireDemoParties(money, workspaces);
}
