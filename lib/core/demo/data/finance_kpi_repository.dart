// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/settings/setting_defaults.g.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/recorded_payments.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'demo_kpi_domain.dart';
import 'demo_money.dart';
import 'workspace_repository.dart';

/// The finance KPIs over the demo's own invoices and matches, with the
/// predicates of `kpi_finance_summary` (0351): invoiced = non-void,
/// non-settlement invoices of the months with a positive total, credit
/// notes named apart; collected = what the matches consumed, by the
/// month of the match on the workspace clock. The demo used to answer
/// "no server in this mode", so the Activity analysis showed nothing.
class DemoFinanceKpiRepository implements FinanceKpiRepository {
  DemoFinanceKpiRepository({
    required this.money,
    required this.workspaces,
    required this.now,
  });

  final DemoMoney money;
  final FakeWorkspaceRepository workspaces;
  final DateTime now;

  static String _month(DateTime d) =>
      yearMonth(d.year, d.month);

  @override
  Future<FinanceSummaryKpi> summary(
    String workspaceId, {
    required String fromMonth,
    required String toMonth,
  }) async {
    final workspace = workspaces.workspaces
        .where((w) => w.id == workspaceId).firstOrNull;
    final currency = workspace?.currencyCode.trim().toUpperCase() ?? '';
    if (currency.isEmpty) {
      throw const KpiUnavailable('the workspace has no currency');
    }
    bool inRange(String? month) =>
        month != null &&
        month.compareTo(fromMonth) >= 0 &&
        month.compareTo(toMonth) <= 0;

    var invoiced = 0, creditNotes = 0, invoices = 0;
    var mixed = false;
    final counted = invoicedIn(
      money.invoices.where((i) => i.workspaceId == workspaceId),
      from: fromMonth,
      to: toMonth,
    );
    for (final (invoice: i, month: _) in counted) {
      if (i.currency.isNotEmpty && i.currency.toUpperCase() != currency) {
        mixed = true;
      }
      if (i.totalCents > 0) {
        invoiced += i.totalCents;
        invoices++;
      } else if (i.totalCents < 0) {
        creditNotes -= i.totalCents;
      }
    }

    final byId = {for (final i in money.invoices) i.id: i};
    var collected = 0, matches = 0;
    for (final m in money.invoiceMatchesStore.values) {
      final invoice = byId[m.invoiceId];
      // A match that consumed no payment (a refunded credit note) holds
      // no row in invoice_match_payments.
      if (m.paymentLedgerId == null || invoice?.workspaceId != workspaceId) {
        continue;
      }
      if (!inRange(_month(WorkspaceTime.wall(m.matchedAt)))) continue;
      collected += m.paidCents;
      matches++;
      if (invoice!.currency.isNotEmpty &&
          invoice.currency.toUpperCase() != currency) {
        mixed = true;
      }
    }

    final sameDays = _sameDays(workspaceId, fromMonth, toMonth, byId);
    final partial = toMonth.compareTo(_month(WorkspaceTime.wall(now))) >= 0;
    return FinanceSummaryKpi(
      fromMonth: fromMonth,
      toMonth: toMonth,
      currency: currency,
      invoicedMinor: invoiced,
      creditNotesMinor: creditNotes,
      collectedMinor: collected, till: money.till()?.kpi(fromMonth, toMonth),
      sameDays: sameDays,
      invoices: invoices,
      matches: matches,
      quality: {
        if (mixed) KpiQuality.unavailable,
        if (partial) KpiQuality.partial,
      },
      reasons: [if (mixed) 'currency_mix', if (partial) 'period_not_over'],
      computedAt: now,
    );
  }

  /// Months that are over, until the day and hour that is now, by the rule of `kpi_same_days`: one such period or one
  /// year earlier, and null for any other. The sums of the strongest days hold as many as the setting says.
  FinanceSameDaysKpi? _sameDays(String workspaceId, String fromMonth, String toMonth, Map<String, Invoice> byId) {
    final wall = WorkspaceTime.wall(now);
    int monthsOf(String month) => int.parse(month.substring(0, 4)) * 12 + int.parse(month.substring(5)) - 1;
    final (first, last, present) = (monthsOf(fromMonth), monthsOf(toMonth), wall.year * 12 + wall.month - 1);
    if (last >= present) return null;
    final months = last - first + 1;
    final back = months * ((present - last) / months).ceil();
    if (back != months && back != 12) return null;
    final lastDay = DateTime(wall.year, wall.month - back + 1, 0).day;
    final day = wall.day < lastDay ? wall.day : lastDay;
    final until = DateTime(wall.year, wall.month - back, day, wall.hour, wall.minute);
    final invoiced = [
      for (final (invoice: i, month: _) in invoicedIn(
        money.invoices.where((i) => i.workspaceId == workspaceId),
        from: fromMonth,
        to: toMonth,
      ))
        (minor: i.totalCents, on: WorkspaceTime.wall(i.issuedAt)),
    ];
    final collected = [
      for (final m in money.invoiceMatchesStore.values)
        if (m.paymentLedgerId != null && byId[m.invoiceId]?.workspaceId == workspaceId)
          if (WorkspaceTime.wall(m.matchedAt) case final on
              when _month(on).compareTo(fromMonth) >= 0 && _month(on).compareTo(toMonth) <= 0)
            (minor: m.paidCents, on: on),
    ];
    int soFar(Iterable<({int minor, DateTime on})> of) =>
        of.where((x) => x.on.isBefore(until)).fold(0, (sum, x) => sum + x.minor);
    int fewDays(Iterable<({int minor, DateTime on})> of) {
      final byDay = <DateTime, int>{};
      for (final x in of) {
        byDay.update(DateTime(x.on.year, x.on.month, x.on.day), (sum) => sum + x.minor, ifAbsent: () => x.minor);
      }
      final strongest = byDay.values.toList()..sort((a, b) => b.compareTo(a));
      return strongest.take(SettingDefaults.kpiFewDays).fold(0, (sum, v) => sum + v);
    }

    final issued = invoiced.where((x) => x.minor > 0);
    return (
      invoicedMinor: soFar(issued),
      creditNotesMinor: -soFar(invoiced.where((x) => x.minor < 0)),
      collectedMinor: soFar(collected),
      fewDaysInvoicedMinor: fewDays(issued),
      fewDaysCollectedMinor: fewDays(collected),
    );
  }
}

/// #2578 — the payments behind the collected figure over the demo's own
/// matches, with the predicates of `workspace_recorded_payments_v1` (0643)
/// and of [DemoFinanceKpiRepository]: a match that consumed a payment, by
/// the local day of the match, newest first, a page of the registry's
/// default size continued by the last row's keys.
class DemoRecordedPaymentsRepository implements RecordedPaymentsRepository {
  DemoRecordedPaymentsRepository({
    required this.money,
    required this.workspaces,
    this.pageSize = SettingDefaults.biDetailPageSize,
  });

  final DemoMoney money;
  final FakeWorkspaceRepository workspaces;
  final int pageSize;

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

  /// One item per part, as the junction keeps them (#3671): a payment split
  /// over two invoices is two items of their own amounts. An invoice with no
  /// part row is read from its one match.
  static List<InvoiceMatch> _partsOf(DemoMoney money) => [
    for (final e in money.invoiceMatchesStore.entries)
      ...(money.invoiceMatchPaymentsStore[e.key] ?? [e.value]),
  ];

  @override
  Future<RecordedPaymentsPage> page(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    RecordedPaymentsCursor? after,
    int? limit,
  }) async {
    final workspace = workspaces.workspaces
        .where((w) => w.id == workspaceId)
        .firstOrNull;
    final currency = workspace?.currencyCode.trim().toUpperCase() ?? '';
    final first = _day(from), last = _day(to);
    final byId = {for (final i in money.invoices) i.id: i};
    final ledger = {for (final e in money.ledger) e.id: e};
    final rows = <RecordedPayment>[];
    for (final m in _partsOf(money)) {
      final invoice = byId[m.invoiceId];
      final paymentId = m.paymentLedgerId;
      if (paymentId == null ||
          invoice == null ||
          invoice.workspaceId != workspaceId) {
        continue;
      }
      final day = _day(WorkspaceTime.wall(m.matchedAt));
      if (day.isBefore(first) || day.isAfter(last)) continue;
      final entry = ledger[paymentId];
      // An account credit is money that was recorded when it came in.
      if (entry?.category == LedgerCategory.adjustment) continue;
      rows.add(
        RecordedPayment(
          // One row per invoice and payment, as the junction row's id.
          id: '${m.invoiceId}:$paymentId',
          matchedAt: m.matchedAt,
          paidOn: entry?.occurredOn,
          amountMinor: m.paidCents,
          currency: invoice.currency.isEmpty
              ? currency
              : invoice.currency.toUpperCase(),
          invoiceId: invoice.id,
          invoiceNumber: invoice.number,
          payerName: invoice.memberName,
          resolution: m.resolution,
          label: entry?.description,
        ),
      );
    }
    int newestFirst(RecordedPayment a, RecordedPayment b) {
      final at = b.matchedAt.compareTo(a.matchedAt);
      return at != 0 ? at : b.id.compareTo(a.id);
    }

    rows.sort(newestFirst);
    final start = after == null
        ? 0
        : rows.indexWhere((r) {
            final at = DateTime.parse(after.matchedAt);
            return r.matchedAt.isBefore(at) ||
                (r.matchedAt.isAtSameMomentAs(at) &&
                    r.id.compareTo(after.id) < 0);
          });
    final size = limit == null || limit > pageSize ? pageSize : limit;
    final rest = start < 0 ? const <RecordedPayment>[] : rows.sublist(start);
    final items = rest.take(size).toList();
    return RecordedPaymentsPage(
      items: items,
      pageSize: size,
      nextCursor: rest.length > size
          ? RecordedPaymentsCursor(
              matchedAt: items.last.matchedAt.toUtc().toIso8601String(),
              id: items.last.id,
            )
          : null,
    );
  }
}
