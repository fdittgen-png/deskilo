// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's answer to which bill takes a charge and what stands on none, by the rules of the server.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;

import '../../../../features/events/domain/workspace_event.dart';
import '../../../../features/money/domain/charge_bills.dart';
import '../demo_money.dart';

/// The bill with the use of [period] that stands for [memberId]; a month with only its fee billed has none.
Invoice? _billOf(DemoMoney money, String memberId, String period) => money.invoices
    .where((i) =>
        i.memberId == memberId &&
        i.period == period &&
        i.voidedAt == null &&
        (i.kind == InvoiceKind.usage || i.kind == InvoiceKind.full))
    .firstOrNull;

/// The first month from [period] on whose bill for the use [memberId] does not have yet.
String demoOpenChargePeriod(DemoMoney money, String memberId, String period) {
  var month = period;
  while (_billOf(money, memberId, month) != null) {
    final first = DateTime.parse('$month-01');
    final next = DateTime(first.year, first.month + 1);
    month = yearMonth(next.year, next.month);
  }
  return month;
}

/// Whose month an accepted service [e] is billed with, and the day its line says when that is not the month it was filed for.
({String period, DateTime? day}) demoAcceptedServiceMonth(DemoMoney money, WorkspaceEvent e) {
  final filed = e.payload['period'] as String? ?? yearMonth(e.createdAt.year, e.createdAt.month);
  final period = demoOpenChargePeriod(money, e.subjectMemberId, filed);
  return (period: period, day: period == (e.payload['wanted_period'] ?? filed) ? null : e.createdAt);
}

/// The day a line of another month's bill says, in the facts the server writes; null for a charge of its own month.
Map<String, Object?>? demoChargeDayFacts(LedgerEntry entry) {
  final day = entry.occurredOn;
  if (day == null || entry.kind != LedgerKind.charge || yearMonth(day.year, day.month) == entry.period) return null;
  return {
    'kind': 'room_day',
    'version': 1,
    'values': {'room': entry.description, 'day': day.toIso8601String().split('T').first},
  };
}

/// Which bill takes a charge in the Demo, and the way of a loose one onto the next bill.
class DemoChargeBills implements ChargeBillPort {
  DemoChargeBills(this._money);

  final DemoMoney _money;

  @override
  Future<ChargeMonth> monthOf(String workspaceId, {required String memberId, required String period}) async =>
      ChargeMonth(period: period, billPeriod: demoOpenChargePeriod(_money, memberId, period));

  @override
  Future<List<LooseCharge>> withoutBill(String workspaceId) async {
    final now = _money.clock();
    final running = yearMonth(now.year, now.month);
    // how many charges of the same words a bill was asked to hold so far
    final seen = <String, int>{};
    final loose = <LooseCharge>[];
    for (final e in [..._money.ledger]..sort((a, b) => a.createdAt.compareTo(b.createdAt))) {
      final bill = _isCharge(e) ? _billOf(_money, e.memberId, e.period) : null;
      if (bill == null) continue;
      final after = bill.issuedAt.isBefore(e.createdAt);
      if (!after) {
        final nth = seen.update('${bill.id}|${e.category.name}|${e.description}', (n) => n + 1, ifAbsent: () => 1);
        final lines = bill.lines.where((l) => l.kind == e.category.name && l.label == e.description).length;
        if (nth <= lines) continue;
      }
      loose.add(LooseCharge(
        id: e.id,
        memberId: e.memberId,
        member: bill.memberName,
        day: e.on,
        what: e.description,
        amountCents: e.amountCents,
        period: e.period,
        toPeriod: demoOpenChargePeriod(_money, e.memberId, e.period.compareTo(running) < 0 ? running : e.period),
        state: after ? LooseChargeState.ready : LooseChargeState.check,
      ));
    }
    return loose..sort((a, b) => a.day.compareTo(b.day));
  }

  /// The server takes the old entry back and writes a new one, and leaves that pair out of every sum; the Demo keeps
  /// the one entry and gives it its new month, which shows the same.
  @override
  Future<int> toNextBill(String workspaceId, {required String requestId, required List<String> chargeIds}) async {
    var moved = 0;
    for (final c in await withoutBill(workspaceId)) {
      if (!chargeIds.contains(c.id) || !c.state.canMove) continue;
      final at = _money.ledger.indexWhere((e) => e.id == c.id);
      _money.ledger[at] = _money.ledger[at].copyWith(period: c.toPeriod, occurredOn: c.day);
      moved++;
    }
    return moved;
  }

  /// Whether [e] is a charge a bill takes: one with a bill of its own is billed already.
  bool _isCharge(LedgerEntry e) =>
      e.kind == LedgerKind.charge &&
      e.ownInvoiceNumber == null &&
      const {LedgerCategory.service, LedgerCategory.package, LedgerCategory.adjustment}.contains(e.category);
}
