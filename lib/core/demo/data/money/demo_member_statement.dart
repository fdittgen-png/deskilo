// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3305 — a member's statement in the Demo, per member and period, as the
// server's `member_statement` (0109, its scans rewritten by 0208) computes it
// from that member's own records: the band fee of their subscription
// percentage, the half-days their reservations used against the entitlement
// the month's open days give, the overage beyond it, and the period's ledger —
// their credits not consumed by an invoice match, less their charges. The
// Demo prices the accessories of a booked seat where the space has them, and
// no other supplement. A month fully before the membership owes nothing.
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
// The whole database, links included: loading it replaces the process-wide one, and a smaller one
// (latest.dart) would drop every link name, UTC among them, for every later reader of the app.
import 'package:timezone/timezone.dart' as tz;

import '../../../time/zone_database.dart';
import '../accessory_repository.dart';
import '../credit_repository.dart';
import '../demo_member_months.dart';
import '../demo_money.dart';
import '../reservation_repository.dart';
import '../workspace_repository.dart';
import 'demo_charge_fixture.dart';

/// Where a space's statement reads what is not money: its members, who is
/// asking, the open days of a month, the half-days a member's reservations
/// used and the half-days their credits covered, what the accessories of the
/// seats they used cost and whether deals apply; #4944 -- and whether the
/// member holds a subscription that month, as the space's charge fixture says;
/// and which months of theirs may be invoiced, whoever left included.
typedef DemoStatementSource = ({
  Member? Function(String memberId) member,
  Member? Function() caller,
  int Function(String period) openDays,
  int Function(String memberId, String period) usedHalfDays,
  int Function(String memberId, String period) creditHalfDays,
  bool Function(String memberId, String period) subscribes,
  int Function(String memberId, String period) accessoryCents,
  bool Function() dealsOn,
  DemoMemberMonths months,
});

/// The half-day boundary the server falls back to (`half_boundary_minutes`,
/// 0109 #446): the Demo's spaces set no other.
const _halfBoundaryMinutes = 12 * 60;

/// Whether every one of [features] is on in the space [workspaceId]: on unless it was turned off.
bool _switchedOn(FakeWorkspaceRepository workspaces, String workspaceId, List<String> features) {
  final flags = workspaces.workspaces.where((w) => w.id == workspaceId).firstOrNull?.featureFlags ?? const {};
  return features.every((f) => flags[f] != false);
}

/// What the active accessories of the seats in [held] cost: each seat once per half-day it was used, as member_statement
/// counts them; nothing where the space keeps no [registry]
/// or has the supplements switched off.
int _accessoryCents(FakeWorkspaceRepository workspaces, FakeAccessoryRepository? registry, String workspaceId,
    Iterable<(Reservation, tz.TZDateTime)> held) {
  if (registry == null || !_switchedOn(workspaces, workspaceId, const ['accessorySupplements'])) return 0;
  final costs = {
    for (final a in registry.accessories)
      if (a.active && a.workspaceId == workspaceId) a.id: a.supplementCents,
  };
  final used = {
    for (final (r, start) in held)
      if (r.seatId case final seat?) (seat, start.day, start.hour * 60 + start.minute < _halfBoundaryMinutes ? 0 : 1),
  };
  return [
    for (final (seat, _, _) in used)
      for (final id in registry.seatAccessories[seat] ?? const <String>{}) costs[id] ?? 0,
  ].fold(0, (sum, cents) => sum + cents);
}

/// The source of the space [workspaceId] in [workspaces], [reservations] and
/// [credits]; [actor] is the member the session acts as.
DemoStatementSource demoStatementSource(
  FakeWorkspaceRepository workspaces,
  FakeReservationRepository reservations,
  String workspaceId, {
  required String Function() actor,
  FakeCreditRepository? credits,
  FakeAccessoryRepository? accessories,
}) {
  loadTimeZones();
  final zone = tz.getLocation(
    workspaces.workspaces.firstWhere((w) => w.id == workspaceId).timezone,
  );
  Member? memberOf(String id) => [
    workspaces.myMember,
    ...workspaces.otherMembers,
  ].where((m) => m.id == id).firstOrNull;
  // The reservations that count, with their start on the space's clock, as
  // member_statement scans them: held, of the member, started in the month.
  Iterable<(Reservation, tz.TZDateTime)> held(String memberId, String period) sync* {
    for (final r in reservations.reservations) {
      if (r.memberId != memberId ||
          !const {
            ReservationStatus.reserved,
            ReservationStatus.checkedIn,
            ReservationStatus.completed,
          }.contains(r.status)) {
        continue;
      }
      final start = tz.TZDateTime.from(r.startsAt, zone);
      if (yearMonth(start.year, start.month) == period) yield (r, start);
    }
  }

  return (
    months: DemoMemberMonths(workspaces),
    member: memberOf,
    caller: () => memberOf(actor()),
    openDays: (period) {
      final first = DateTime.parse('$period-01');
      final open = workspaces.openWeekdays[workspaceId] ?? const [1, 2, 3, 4, 5];
      final closed = {
        for (final c in workspaces.closureDays)
          if (c.workspaceId == workspaceId)
            DateTime(c.day.year, c.day.month, c.day.day),
      };
      var days = 0;
      for (var d = first; d.month == first.month; d = DateTime(d.year, d.month, d.day + 1)) {
        if (open.contains(d.weekday) && !closed.contains(d)) days++;
      }
      return days;
    },
    subscribes: (memberId, period) {
      final m = memberOf(memberId);
      return demoHoldsSubscription(workspaceId, period,
          subscriptionPct: m?.subscriptionPct ?? 100, joinedAt: m?.joinedAt);
    },
    // One half-day per distinct (day, half) a reservation STARTS in, on the
    // space's clock (0109/0208): a booking across noon counts its morning.
    usedHalfDays: (memberId, period) => {
      for (final (_, start) in held(memberId, period))
        (start.year, start.month, start.day,
            start.hour * 60 + start.minute < _halfBoundaryMinutes ? 0 : 1),
    }.length,
    dealsOn: () => _switchedOn(workspaces, workspaceId, const ['priceNegotiations', 'moneyTab']),
    accessoryCents: (memberId, period) =>
        _accessoryCents(workspaces, accessories, workspaceId, held(memberId, period)),
    // The month's live credit uses (0237 member_credit_uses_in_period).
    creditHalfDays: (memberId, period) {
      final ids = {for (final (r, _) in held(memberId, period)) r.id};
      return (credits?.uses ?? const [])
          .where((u) => u.releasedAt == null && ids.contains(u.reservationId))
          .fold(0, (n, u) => n + u.halfDays);
    },
  );
}

/// What [memberId]'s rentals were charged, beside the entries of [m]'s own ledger; none where the space rents nothing out.
Iterable<LedgerEntry> demoRentalLedger(DemoMoney m, String memberId) =>
    m.standaloneInvoiceCommands.rentals?.call()?.ledgerOf(memberId) ?? const [];

/// What [memberId]'s rentals add to the month [period]: those on an invoice of their own are left out, of the month's lines
/// and of its balance alike.
Iterable<LedgerEntry> demoRentalsOfMonth(DemoMoney m, String memberId, String period) =>
    demoRentalLedger(m, memberId).where((e) => e.period == period && e.ownInvoiceNumber == null);

/// [memberId]'s statement of [period] over [m]'s money and [source].
Statement demoMemberStatement(
  DemoMoney m,
  DemoStatementSource source,
  String memberId,
  String period,
) {
  final member = source.member(memberId);
  final contractPct = member?.subscriptionPct ?? 100;
  final policy = member?.overagePolicy ?? m.statement.overagePolicy;
  final joined = member?.joinedAt;
  if (joined != null &&
      period.compareTo(yearMonth(joined.year, joined.month)) < 0) {
    return Statement(
      period: period,
      subscriptionPct: contractPct,
      feeCents: 0,
      includedHalfDays: 0,
      openDays: 0,
      usedHalfDays: 0,
      extraHalfDays: 0,
      overageCents: 0,
      creditsCents: 0,
      balanceCents: 0,
      overagePolicy: policy,
    );
  }
  // #4944 -- no fee, allowance or overage without a contract of the space.
  final pct = source.subscribes(memberId, period) ? contractPct : 0;
  final band = m.feeBands
      .where((b) => b.fromPct < pct && pct <= b.toPct)
      .firstOrNull;
  // The deal that holds for the month goes before the band, while deals are switched on.
  final deal = source.dealsOn() ? demoDealIn(m, memberId, DateTime.parse('$period-01')) : null;
  // Nobody owes a fee for a month that began after they left, or in the pause they left from.
  final fee = pct == 0 || source.months.withoutFee(memberId, period) ? 0 : deal?.feeCents ?? band?.feeCents ?? 0;
  final rate = pct == 0 ? 0 : deal?.overageFeeCents ?? band?.overageFeeCents ?? 0;
  final accessories = (source.accessoryCents(memberId, period) * (100 - (deal?.discountPercent ?? 0)) / 100).round();
  final openDays = source.openDays(period);
  final included = (openDays * 2 * pct / 100).ceil();
  final used = source.usedHalfDays(memberId, period);
  // #4843 — the month's extensions (accepted requests, passes sold) raise
  // the allowance, as member_statement adds quota_extensions to it.
  final granted = m.useCatalogue.grantedHalfDays(memberId, period);
  // Credit-covered half-days are not billed as overage (0237).
  final covered = source.creditHalfDays(memberId, period);
  // Half-days a package paid for are not charged again; those of an approved request are.
  final beyond = used - included - covered - m.useCatalogue.paidHalfDays(memberId, period);
  final extra = beyond > 0 ? beyond : 0;
  // What an invoice match used of a credit settled that invoice: it does
  // not improve the month a second time (#3671: only what is left counts). Charges always count.
  final rentals = demoRentalsOfMonth(m, memberId, period).fold(0, (int n, e) => n + e.amountCents);
  final credits = m.ledger
      .where((e) =>
          e.memberId == memberId &&
          e.period == period &&
          // #3601 — the subscription is charged once: by the fee band above.
          // Its ledger line is what the invoicing wizard bills, not a second
          // charge of the same month.
          e.category != LedgerCategory.subscription &&
          (e.kind != LedgerKind.credit || m.remainingOf(e) > 0))
      .fold(0, (int n, e) =>
          n + (e.kind == LedgerKind.credit ? m.remainingOf(e) : -e.amountCents)) - rentals;
  return Statement(
    period: period,
    subscriptionPct: pct,
    feeCents: fee,
    includedHalfDays: included,
    openDays: openDays,
    usedHalfDays: used,
    extraHalfDays: extra,
    overageCents: extra * rate,
    creditsCents: credits,
    accessorySupplementCents: accessories,
    balanceCents: credits - fee - extra * rate - accessories,
    overagePolicy: policy,
    overageRateCents: rate,
    grantedHalfDays: granted,
    remainingHalfDays: included + granted - used > 0 ? included + granted - used : 0,
  );
}
