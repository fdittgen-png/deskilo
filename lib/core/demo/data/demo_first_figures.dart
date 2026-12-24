// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures the Overview puts first for a kind of business, in the Demo: each read from the very list its tile opens,
// so that the two always say the same number.
import '../../../features/money/domain/business_payables.dart';
import '../../../features/money/domain/business_receivables.dart';
import '../../../features/money/domain/counter_book.dart';
import '../../../features/money/domain/customer_quote.dart';
import '../../../features/stock/domain/stock_reorder.dart';
import '../../../features/workspace/domain/kpi_contract.dart';
import '../../../features/workspace/domain/kpi_overview.dart';
import 'demo_session_analysis.dart';

/// Counts the six figures from the Demo's lists. Each list is asked for only when its figure is, so a space without a
/// till or a stock never builds one.
class DemoFirstFigures {
  const DemoFirstFigures({
    required this.receivables,
    required this.payables,
    required this.receipts,
    required this.quotes,
    required this.reorder,
  });

  final BusinessReceivablesRepository Function() receivables;
  final BusinessPayablesRepository Function() payables;
  final CounterBookPort Function() receipts;
  final CustomerQuoteRepository Function() quotes;
  final StockReorder Function() reorder;

  /// The figure [kpiId] of [workspaceId], whose own currency is [currency], read at [now]; [current] is false for a past
  /// period, which gets today's value and says so.
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required DemoSessionAnalysis analysis,
    required String currency,
    required DateTime now,
    required bool current,
  }) async {
    OverviewFigure count(int n, {int? days}) => _figure(value: n, count: n, days: days, read: (now: now, current: current));
    OverviewFigure money(Iterable<OverviewAmount> parts) {
      final sums = <String, int>{};
      for (final p in parts) {
        if (p.minor != 0) sums.update(p.currency, (s) => s + p.minor, ifAbsent: () => p.minor);
      }
      return _figure(
        value: sums.length > 1 ? null : sums.values.firstOrNull ?? 0,
        count: parts.length,
        currency: sums.length == 1 ? sums.keys.single : currency,
        amounts: [for (final c in sums.keys.toList()..sort()) (currency: c, minor: sums[c]!)],
        read: (now: now, current: current),
      );
    }

    switch (kpiId) {
      case openReceivablesKpiId:
        final summary = await receivables().summary(workspaceId);
        return money([for (final r in summary.rows) (currency: r.currency, minor: r.receivableCents)]);
      case openPayablesKpiId:
        final suppliers = await payables().supplierBalances(workspaceId);
        final people = await payables().memberReimbursements(workspaceId);
        return money([
          for (final s in suppliers) (currency: s.currency, minor: s.remainingCents),
          for (final p in people.rows) (currency: p.currency, minor: p.remainingCents),
        ]);
      case counterTodayKpiId:
        final book = await receipts().book(workspaceId);
        return money([
          for (final r in book.receipts)
            if (r.finalized && r.isSale && r.finalizedAt != null && analysis.isToday(workspaceId, r.finalizedAt!))
              (currency: r.currency, minor: r.totalMinor),
        ]);
      case openQuotesKpiId:
        final all = await quotes().quotes(workspaceId);
        return count(all.where((q) => q.status == QuoteStatus.sent && !q.expired).length);
      case appointmentsAheadKpiId:
        final ahead = await analysis.appointmentsAhead(workspaceId);
        return count(ahead.count, days: ahead.days);
      case stockBelowMinimumKpiId:
        return count((await reorder().low(workspaceId)).length);
      default:
        throw KpiUnavailable('no overview figure $kpiId');
    }
  }

  /// One answer in the server's words; [read] says when it was read and whether the period asked for is running.
  OverviewFigure _figure({
    required int? value,
    required int count,
    required ({DateTime now, bool current}) read,
    String currency = '',
    int? days,
    List<OverviewAmount> amounts = const [],
  }) => OverviewFigure(
    value: value,
    count: count,
    currency: currency,
    days: days,
    amounts: amounts,
    quality: {if (value == null) KpiQuality.unavailable, if (!read.current) KpiQuality.notRecorded},
    reasons: [if (value == null) 'several_currencies', if (!read.current) 'current_state'],
    computedAt: read.now,
  );
}
