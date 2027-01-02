// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367, #4576 -- the Demo drawer's day close: the day's closed sessions numbered in one report (cash and card sales,
// the counts and their differences, the cash moved in and out), the closes listed, and the Demo's seeded closed day.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show compareDocumentNumbers;

import '../../../codes/dk_code.dart';
import 'demo_drawer_rules.dart';
import 'demo_drawer_setup.dart';
import 'demo_drawer_store.dart';
import 'demo_till_domain.dart';

/// What one way of paying ([kind]) brought at one till on one closed day and that reaches the bank later.
typedef DemoCardDay = ({String tillId, String till, String day, String kind, int minor});

class DemoDrawerDay {
  DemoDrawerDay(this._t, this._s);

  final DemoDrawerSetup _t;
  final DemoDrawerStore _s;

  Future<List<DayCloseRow>> dayCloses(String workspaceId) async {
    if (!_t.canSeeFinances()) {
      throw demoDrawerRefused(
        DkCode.dkn01,
        'not allowed to see the finances of the counter',
      );
    }
    final rows = [
      for (final (_, r) in _s.closes)
        DayCloseRow(
          id: r.dayCloseId,
          number: r.number,
          businessDate: r.businessDate,
        ),
    ];
    return rows.reversed.toList();
  }

  /// The report of the closed sessions not yet in a close. Its sales by tax rate stay empty here: the Demo's till keeps the
  /// cash taken per session, not the tax breakdown of each receipt.
  Future<DayReport> closeDay(
    String workspaceId, {
    required String requestId,
    String? siteId,
    required String businessDate,
  }) async {
    if (_s.answered[requestId] != null) return _s.replayed(requestId);
    if (!_t.canSeeFinances()) {
      throw demoDrawerRefused(
        DkCode.dkn01,
        'not allowed to see the finances of the counter',
      );
    }
    if (_s.closes.any((c) => c.$2.businessDate == businessDate)) {
      throw demoDrawerRefused(
        DkCode.dkl14,
        'this day is already closed',
        reason: 'day_closed',
      );
    }
    for (final t in _s.tills) {
      if (_s.openOn(t.id) != null) {
        throw demoDrawerRefused(
          DkCode.dkl14,
          'a till is still open',
          reason: 'till_open',
          more: {'till_id': t.id, 'name': t.name},
        );
      }
    }
    final sessions = _s.sessions.values
        .where((s) => s.closed && !s.inDayClose)
        .toList();
    if (sessions.isEmpty) {
      throw demoDrawerRefused(
        DkCode.dkl14,
        'nothing to close on this day',
        reason: 'nothing_to_close',
      );
    }
    final report = _report(sessions, businessDate);
    for (final s in sessions) {
      s
        ..inDayClose = true
        ..businessDate = businessDate;
    }
    _s.closes.add((businessDate, report));
    return _s.answered[requestId] = report;
  }

  /// #4867 -- the day's sales by tax rate, the highest rate first.
  List<DayRate> _rates(List<DemoDrawerSession> sessions) {
    final by = <num, ({int gross, int tax})>{};
    for (final s in sessions) {
      for (final e in s.byRate.entries) {
        final r = by[e.key];
        by[e.key] = (gross: (r?.gross ?? 0) + e.value.gross, tax: (r?.tax ?? 0) + e.value.tax);
      }
    }
    return [
      for (final e in by.entries.toList()..sort((a, b) => b.key.compareTo(a.key)))
        DayRate(
          percent: '${e.key}',
          category: 'S',
          grossMinor: e.value.gross,
          netMinor: e.value.gross - e.value.tax,
          taxMinor: e.value.tax,
        ),
    ];
  }

  /// What every closed day sent to the bank: one row for each session that banked something.
  List<({String sessionId, String till, String day, int minor})> sentToBank() => [
    for (final s in _s.sessions.values)
      if (s.businessDate case final day? when s.banked > 0)
        (sessionId: s.id, till: _s.till(s.tillId)?.name ?? '', day: day, minor: s.banked),
  ];

  /// The card sales of every closed day and till, and its meal vouchers, each less what was given back that way, the oldest first.
  List<DemoCardDay> cardSales() {
    final sums = <(String, String, String), int>{};
    for (final s in _s.sessions.values) {
      if (s.businessDate case final day? when s.inDayClose) {
        for (final (kind, sold) in [('card', s.cardSales), ('meal_voucher', s.voucherSales)]) {
          sums[(day, s.tillId, kind)] = (sums[(day, s.tillId, kind)] ?? 0) + sold - (s.refunds[kind] ?? 0);
        }
      }
    }
    return [
      for (final MapEntry(key: (day, till, kind), value: minor) in sums.entries)
        if (minor != 0) (tillId: till, till: _s.till(till)?.name ?? '', day: day, kind: kind, minor: minor),
    ]..sort((a, b) => a.day.compareTo(b.day));
  }

  /// [numbers] of several tills in the order they were issued: one series after the other as they began, each by its numbers.
  List<String> _asIssued(List<String> numbers) {
    final series = <String, List<String>>{};
    for (final n in numbers) {
      (series[n.replaceAll(RegExp('[0-9]+'), '#')] ??= []).add(n);
    }
    return [for (final s in series.values) ...s..sort(compareDocumentNumbers)];
  }

  /// The numbered report of the closed [sessions] on [businessDate].
  DayReport _report(List<DemoDrawerSession> sessions, String businessDate) {
    final sold = sessions.fold<int>(0, (a, s) => a + s.cashSales);
    final card = sessions.fold<int>(0, (a, s) => a + s.cardSales);
    final vouchers = sessions.fold<int>(0, (a, s) => a + s.voucherSales);
    final numbers = _asIssued([for (final s in sessions) ...s.receipts]);
    final id = _s.id('day');
    _s.closeReceipts[id] = numbers.toSet();
    return DayReport(
      dayCloseId: id,
      number: 'DC-${(_s.closes.length + 1).toString().padLeft(4, '0')}',
      businessDate: businessDate,
      sessions: [
        for (final s in sessions)
          DaySession(
            till: _s.tills.firstWhere((t) => t.id == s.tillId).name,
            floatMinor: s.floatMinor,
            expectedMinor: s.expected,
            countedMinor: s.counted,
            differenceMinor: s.counted - s.expected,
            differenceReason: s.reason,
            bankedMinor: s.banked,
            unresolvedCardMinor: 0,
            closedWithUnsent: s.unsent != null,
            approvedBy: s.second.approvedBy,
            decidedAlone: s.second.decidedAlone,
            unsentCount: s.unsent?.count,
            unsentMinor: s.unsent?.minor,
          ),
      ],
      differencesMinor: sessions.fold(0, (a, s) => a + s.counted - s.expected),
      salesByRate: _rates(sessions),
      salesByTender: {
        if (sold != 0) 'cash': sold,
        if (card != 0) 'card': card,
        if (vouchers != 0) 'meal_voucher': vouchers,
      },
      salesTotalMinor: sold + card + vouchers,
      firstReceipt: numbers.isEmpty ? '' : numbers.first,
      lastReceipt: numbers.isEmpty ? '' : numbers.last,
      correctionsMinor: sessions.fold(0, (a, s) => a + s.corrections),
      refunds: {
        for (final kind in {for (final s in sessions) ...s.refunds.keys})
          kind: sessions.fold(0, (a, s) => a + (s.refunds[kind] ?? 0)),
      },
      paidInMinor: sessions.fold(0, (a, s) => a + s.sum('paid_in')),
      paidOutMinor: sessions.fold(0, (a, s) => a + s.sum('paid_out')),
    );
  }

  /// #4367 -- the Demo's closed day, as the server keeps one: a paid-out of [paidOutMinor] for the expense
  /// [purchaseId] paid, the count of [countedMinor] closed with the business's own reason [reason] (named
  /// [reasonName] in the list of reasons; none where nothing was missing), and the day [businessDate] closed with the
  /// session in its report.
  void seedClosedDay(
    String sessionId, {
    ({int minor, String purchaseId})? paidOut,
    required int countedMinor,
    ({String code, String name})? reason,
    required String businessDate,
    bool decidedAlone = false,
  }) {
    if (reason != null && !_s.reasons.any((r) => r.code == reason.code)) {
      _s.reasons.add(
        CashReason(
          code: reason.code,
          builtin: false,
          name: reason.name,
          processes: const {CashReasonProcess.countDifference},
          position: 100,
        ),
      );
    }
    final s = _s.sessions[sessionId]!
      ..second = (approvedBy: null, decidedAlone: decidedAlone)
      ..closed = true
      ..counted = countedMinor
      ..reason = reason?.code ?? ''
      ..inDayClose = true
      ..businessDate = businessDate;
    if (paidOut != null) {
      final day = DateTime.parse('${businessDate}T00:00:00Z');
      s.entries.add(
        DemoDrawerEntry('paid_out', paidOut.minor, purchase: paidOut.purchaseId, id: _s.id('entry'), day: day),
      );
    }
    _s.closes.add((businessDate, _report([s], businessDate)));
  }

  Future<DayReport> dayReport(
    String workspaceId, {
    required String dayCloseId,
  }) async {
    if (!_t.canSeeFinances()) {
      throw demoDrawerRefused(
        DkCode.dkn01,
        'not allowed to read the day report',
      );
    }
    final found = _s.closes
        .where((c) => c.$2.dayCloseId == dayCloseId)
        .firstOrNull;
    if (found == null) {
      throw demoDrawerRefused(
        DkCode.dkl14,
        'not a day close of this business',
        reason: 'day_unknown',
      );
    }
    return found.$2;
  }
}
