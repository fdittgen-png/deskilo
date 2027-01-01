// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The capacity and purchase figures of the demonstration, computed from the
// session's own plan, bookings and purchase documents with the predicates
// the server states in the KPI catalogue. The demo used to answer "no
// server in this mode", so the capacity tile and the purchase cards had
// nothing to show. The cost figures (contribution, depreciation, unbilled
// commitments) still need the server's ledger of every source and stay
// unavailable.
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/kpi_bank.dart';
import 'package:deskilo/features/workspace/domain/kpi_purchases.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../features/workspace/domain/closure_day.dart';
import '../../time/calendar_days.dart';
import 'bank_statement_repository.dart';
import 'demo_bank_domain.dart' show BankLineStatus, StoredBankLine;
import 'floor_plan_repository.dart';
import 'purchase_repository.dart';
import 'reservation_repository.dart';

/// `kpi_seat_capacity` over the demo: every seat offers the working day
/// (nine hours, Monday to Friday); a booking counts for the hours it holds
/// a seat inside the window.
class DemoCapacityKpiRepository implements KpiRepository {
  DemoCapacityKpiRepository({
    required this.plan,
    required this.reservations,
    required this.now,
    this.closureDays = const [],
  });

  /// The space's closure days: a closed day offers no seat-hour (#3601), as
  /// the KPI's own definition says ("minus closure days").
  final Iterable<ClosureDay> closureDays;

  final FakeFloorPlanRepository plan;
  final FakeReservationRepository reservations;
  final DateTime now;

  static const _openHours = 9;

  /// The days of [from, to) and how many of them offer seats: a weekday that
  /// is not one of the space's closure days (#3601).
  ({int days, int openDays}) _countDays(
    DateTime from,
    DateTime to,
    String workspaceId,
  ) {
    final closed = {
      for (final c in closureDays)
        if (c.workspaceId == workspaceId)
          DateTime(c.day.year, c.day.month, c.day.day),
    };
    var days = 0, openDays = 0;
    for (var d = from; d.isBefore(to); d = addCalendarDays(d, 1)) {
      days++;
      if (d.weekday <= DateTime.friday &&
          !closed.contains(DateTime(d.year, d.month, d.day))) {
        openDays++;
      }
    }
    return (days: days, openDays: openDays);
  }

  @override
  Future<SeatCapacityKpi> seatCapacity(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    String? levelId,
  }) async {
    final offices = {
      for (final o in plan.offices)
        if (levelId == null || o.levelId == levelId) o.id,
    };
    final desks = {
      for (final d in plan.desks)
        if (offices.contains(d.officeId)) d.id,
    };
    final seats = {
      for (final s in plan.seats)
        if (s.workspaceId == workspaceId &&
            s.resourceKind == ResourceKind.seat &&
            desks.contains(s.deskId))
          s.id,
    };
    final (:days, :openDays) = _countDays(from, to, workspaceId);
    var reserved = 0.0;
    for (final r in reservations.reservations) {
      if (r.workspaceId != workspaceId ||
          !seats.contains(r.seatId) ||
          r.status == ReservationStatus.cancelled ||
          r.status == ReservationStatus.released) {
        continue;
      }
      final start = r.startsAt.isBefore(from) ? from : r.startsAt;
      final end = r.endsAt.isAfter(to) ? to : r.endsAt;
      if (end.isAfter(start)) {
        reserved += end.difference(start).inMinutes / 60;
      }
    }
    return SeatCapacityKpi(
      from: from,
      to: to,
      physicalSeatHours: seats.length * days * 24.0,
      offeredSeatHours: seats.length * openDays * _openHours * 1.0,
      reservedSeatHours: reserved,
      reservedOutsideOfferedSeatHours: 0,
      overlappingSeatHours: 0,
      seats: seats.length,
      roomsWithoutSeats: 0,
      offeredRoomHours: 0,
      reservedRoomHours: 0,
      quality: {
        if (seats.isEmpty) KpiQuality.notApplicable,
        if (to.isAfter(now)) KpiQuality.partial,
      },
      reasons: [
        if (seats.isEmpty) 'no_seats',
        if (to.isAfter(now)) 'period_not_over',
      ],
      computedAt: now,
    );
  }
}

/// #5294 -- what the lines out of [bank] carry of each payment, by its id:
/// the legs `kpi_purchases_summary` reads to say what the bank confirmed.
Future<Map<String, int>> demoBankPaymentLegs(
  FakeBankStatementRepository bank,
) async {
  final legs = <String, int>{};
  for (final s in bank.statements) {
    for (final l in await bank.fetchLines(s.id)) {
      if (l.isMoneyIn) continue;
      for (final p in l.payments) {
        legs[p.id] = (legs[p.id] ?? 0) + p.amountCents;
      }
    }
  }
  return legs;
}

/// `kpi_purchases_summary` over the demo's purchase documents and the
/// claims and payables they left.
class DemoPurchaseKpiRepository implements PurchaseKpiRepository {
  DemoPurchaseKpiRepository({
    required this.purchases,
    required this.now,
    this.currency = 'EUR',
    this.bankLegs,
  });

  final FakePurchaseRepository purchases;
  final DateTime now;

  /// What the space's bank lines carry of each payment ([demoBankPaymentLegs]);
  /// without bank lines nothing is confirmed.
  final Future<Map<String, int>> Function()? bankLegs;

  /// The space's currency: a US space does not read in euros.
  final String currency;

  /// #3832 - a document or a payable in another currency is never added to
  /// the space's own: the figure it would enter is unknown (`currency_mix`),
  /// as the vendor figures already answer it.
  bool _foreign(String c) => c.isNotEmpty && c != currency;

  /// What the payables owe and have been paid in [inRange], and whether one
  /// of them is in another currency than the space's.
  ({
    int supplierDue,
    int memberDue,
    int outflows,
    int outflowCount,
    int confirmed,
    bool apMixed,
    bool memberMixed,
    bool outflowMixed,
  })
  _payableFigures(bool Function(DateTime? d) inRange, Map<String, int> legs) {
    var supplierDue = 0, memberDue = 0, outflows = 0, outflowCount = 0;
    var confirmed = 0;
    var apMixed = false, memberMixed = false, outflowMixed = false;
    for (final row in purchases.payables) {
      final o = row.obligation;
      final other = _foreign(o.currency);
      final open = other && o.remainingCents > 0;
      if (o.creditorKind == CreditorKind.supplier) {
        supplierDue += o.remainingCents;
        apMixed |= open;
      } else {
        memberDue += o.remainingCents;
        memberMixed |= open;
      }
      for (final a in o.allocations) {
        if (a.isReversal || a.reversed || !inRange(a.paidOn)) continue;
        outflows += a.amountCents;
        outflowCount++;
        // #5294 -- what the lines carry of it, never more than the payment.
        final carried = legs[a.id] ?? 0;
        confirmed += carried < a.amountCents ? carried : a.amountCents;
        outflowMixed |= other;
      }
    }
    return (
      supplierDue: supplierDue,
      memberDue: memberDue,
      outflows: outflows,
      outflowCount: outflowCount,
      confirmed: confirmed,
      apMixed: apMixed,
      memberMixed: memberMixed,
      outflowMixed: outflowMixed,
    );
  }

  @override
  Future<PurchaseSummaryKpi> summary(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    bool inRange(DateTime? d) {
      if (d == null) return false;
      final month = yearMonth(d.year, d.month);
      return month.compareTo(fromMonth) >= 0 && month.compareTo(toMonth) <= 0;
    }

    final legs = await bankLegs?.call() ?? const <String, int>{};
    final f = _payableFigures(inRange, legs);
    final pending = [
      for (final p in await purchases.fetchPurchases(workspaceId))
        if (p.state == PurchaseState.pending) p,
    ];
    final pendingMixed = pending.any((p) => _foreign(p.currency));
    final mixed = f.apMixed || f.memberMixed || f.outflowMixed || pendingMixed;
    final partial = toMonth.compareTo(yearMonth(now.year, now.month)) >= 0;
    return PurchaseSummaryKpi(
      fromMonth: fromMonth,
      toMonth: toMonth,
      currency: currency,
      apOutstandingMinor: f.apMixed ? null : f.supplierDue,
      memberDueMinor: f.memberMixed ? null : f.memberDue,
      pendingCount: pending.length,
      pendingMinor: pendingMixed
          ? null
          : pending.fold<int>(0, (s, p) => s + p.grossCents),
      outflowsMinor: f.outflowMixed ? null : f.outflows,
      outflows: f.outflowCount,
      outflowsConfirmedMinor: f.outflowMixed ? null : f.confirmed,
      quality: {
        if (mixed) KpiQuality.unavailable,
        if (partial) KpiQuality.partial,
      },
      reasons: [if (mixed) 'currency_mix', if (partial) 'period_not_over'],
      computedAt: now,
    );
  }
}

/// What of movement [l] no payment took, as `bank_line_left_cents`: a movement in still to review is free as a whole,
/// though nobody may give it yet.
int _leftOf(StoredBankLine l) {
  if (!l.isMoneyIn) return l.leftCents;
  return l.status == BankLineStatus.review ? l.amountCents : l.leftOnLineCents;
}

/// #5206 -- the bank figures over the space's own statement lines, by the
/// server's rules (`bankAccountOf`, `kpi_bank_movements`).
class DemoBankKpiRepository implements BankKpiRepository {
  DemoBankKpiRepository({required this.bank, required this.now});

  final FakeBankStatementRepository bank;
  final DateTime now;

  @override
  Future<BankMovementsKpi> movements(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    DateTime month(String m, [int day = 1]) => DateTime.utc(
      int.parse(m.substring(0, 4)),
      int.parse(m.substring(5)) + (day == 1 ? 0 : 1),
      day,
    );
    final statements = await bank.fetchStatements(workspaceId);
    final start = month(fromMonth);
    final end = month(toMonth, 0);
    // An account none of whose statements reaches into the months is not part
    // of the answer.
    final keys = {
      for (final s in statements)
        if (!s.to.isBefore(start) && !s.from.isAfter(end))
          (s.account, s.currency),
    };
    final accounts = [
      for (final (account, currency) in keys)
        bankAccountOf(
          account: account,
          currency: currency,
          periods: [
            for (final s in statements)
              if (s.account == account && s.currency == currency)
                (from: s.from, to: s.to),
          ],
          lines: [
            for (final s in statements)
              if (s.account == account && s.currency == currency)
                for (final l in await bank.fetchLines(s.id))
                  (
                    booking: l.bookingDate,
                    amount: l.amountCents,
                    left: _leftOf(l),
                    status: l.status.wire,
                    ownTransfer: l.setAside?.kind.wire == 'own_transfer',
                    ownMoney: l.booked.ownMoneyCents,
                  ),
          ],
          start: start,
          end: end,
        ),
    ]..sort((a, b) => a.account.compareTo(b.account));
    return bankMovementsOver(fromMonth, toMonth, accounts, now);
  }
}
