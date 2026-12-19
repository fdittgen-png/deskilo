// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5206 — the bank figures of the Demo, read from the space's own
// statement lines by the server's rules (`kpi_bank_movements`): by the
// bank's booking day, per account and currency, a duplicate no movement, a
// line open or to review unexplained for what is left of it, a recorded
// payment and a line set aside counted and reported apart.
import '../../../features/money/domain/bank/bank_records.dart';
import '../../../features/workspace/domain/kpi_bank.dart';
import '../../../features/workspace/domain/kpi_contract.dart';
import 'bank_statement_repository.dart';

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
    final start = DateTime.utc(
      int.parse(fromMonth.substring(0, 4)),
      int.parse(fromMonth.substring(5)),
    );
    final end = DateTime.utc(
      int.parse(toMonth.substring(0, 4)),
      int.parse(toMonth.substring(5)) + 1,
    ).subtract(const Duration(days: 1));
    final byAccount = <(String, String), List<StoredBankStatement>>{};
    for (final s in await bank.fetchStatements(workspaceId)) {
      byAccount.putIfAbsent((s.account, s.currency), () => []).add(s);
    }
    final accounts = <BankAccountMovements>[];
    for (final MapEntry(key: (account, currency), value: statements)
        in byAccount.entries) {
      bool covered(DateTime d) => statements.any(
        (s) => !d.isBefore(_day(s.from)) && !d.isAfter(_day(s.to)),
      );
      var covers = true;
      for (var d = start; !d.isAfter(end); d = d.add(const Duration(days: 1))) {
        if (!covered(d)) covers = false;
      }
      var (inC, outC, unIn, unOut, recIn, asideIn, asideOut, n) = (
        0,
        0,
        0,
        0,
        0,
        0,
        0,
        0,
      );
      for (final s in statements) {
        for (final l in await bank.fetchLines(s.id)) {
          final day = _day(l.bookingDate);
          if (day.isBefore(start) || day.isAfter(end)) continue;
          if (l.status == BankLineStatus.duplicate) continue;
          n++;
          final open = l.status.isOpen;
          final setAside = l.status == BankLineStatus.setAside;
          if (l.isMoneyIn) {
            inC += l.amountCents;
            if (open) unIn += l.amountCents;
            if (l.status == BankLineStatus.recorded) recIn += l.amountCents;
            if (setAside) asideIn += l.amountCents;
          } else {
            outC -= l.amountCents;
            if (open) unOut += l.leftCents;
            if (setAside) asideOut -= l.amountCents;
          }
        }
      }
      accounts.add(
        BankAccountMovements(
          account: account,
          currency: currency,
          firstDay: _day(
            statements
                .map((s) => s.from)
                .reduce((a, b) => a.isBefore(b) ? a : b),
          ),
          lastDay: _day(
            statements.map((s) => s.to).reduce((a, b) => a.isAfter(b) ? a : b),
          ),
          coversPeriod: covers,
          inMinor: inC,
          outMinor: outC,
          unexplainedInMinor: unIn,
          unexplainedOutMinor: unOut,
          recordedInMinor: recIn,
          setAsideInMinor: asideIn,
          setAsideOutMinor: asideOut,
          lines: n,
        ),
      );
    }
    accounts.sort((a, b) {
      final c = a.account.compareTo(b.account);
      return c != 0 ? c : a.currency.compareTo(b.currency);
    });
    final thisMonth =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}';
    final partial = toMonth.compareTo(thisMonth) >= 0;
    return BankMovementsKpi(
      fromMonth: fromMonth,
      toMonth: toMonth,
      accounts: accounts,
      quality: {
        if (accounts.isEmpty) KpiQuality.unavailable,
        if (partial) KpiQuality.partial,
      },
      reasons: [
        if (accounts.isEmpty) 'no_statements',
        if (accounts.isNotEmpty && accounts.any((a) => !a.coversPeriod))
          'coverage_partial',
        if (partial) 'period_not_over',
      ],
      computedAt: now,
    );
  }
}

DateTime _day(DateTime d) => DateTime.utc(d.year, d.month, d.day);
