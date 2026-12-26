// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The run that issues a business's invoices by itself, in the Demo, by the rule of the server (billing_periods_due,
// billing_business_run): a month's subscription from its day on, the days in advance counted from the first of the month;
// a day the run missed made up while the month lasts; once per customer and month; and what could not be issued kept with
// the reason and tried again until the invoice is there. The Demo has no night, so the run takes place when the app starts
// it, and it issues the use of the month that is over as it does for a person who starts it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../features/money/domain/billing_rules.dart';
import '../../../../features/money/domain/invoicing_wizard.dart' show lineBelongsTo;
import '../../../../features/workspace/domain/member.dart';
import '../../../../features/workspace/domain/workspace_feature.dart';
import '../../../trace/trace_logger.dart';
import '../demo_money.dart';

/// What the run reads beside the money: the customers of the business with their names, the day in its calendar and the
/// features it has on.
typedef DemoBillingRunSource = ({
  List<Member> Function() customers,
  String Function(String memberId) name,
  DateTime Function() today,
  Set<WorkspaceFeature> Function() features,
});

/// The months whose subscription is due on [today]: the next month from its day on, the current one when its day lies after
/// [lookedThrough], the last day a run looked at. Never a month of the past.
List<String> demoBillingPeriodsDue(DateTime today, int advanceDays, DateTime lookedThrough) {
  DateTime dayOf(DateTime first) => DateTime(first.year, first.month, first.day - advanceDays);
  final current = DateTime(today.year, today.month);
  final next = DateTime(today.year, today.month + 1);
  return [
    if (dayOf(current).isAfter(lookedThrough)) yearMonth(current.year, current.month),
    if (!today.isBefore(dayOf(next))) yearMonth(next.year, next.month),
  ];
}

/// The runs of one Demo business over its money store.
class DemoBillingRun {
  DemoBillingRun(this._m);

  final DemoMoney _m;

  /// Null in a test fake and in a business whose runs the Demo does not perform: the run then issues nothing.
  DemoBillingRunSource? source;

  /// The last day a run looked at; null before the first run.
  DateTime? lookedThrough;

  /// The days in advance of the last run, so that a change of them loses no month.
  int? _lastAdvance;

  /// Issues what is due now and answers how many invoices that were; what could not be issued is kept with its reason.
  Future<int> run(String workspaceId) async {
    final from = source;
    if (from == null) return 0;
    final today = from.today();
    final features = from.features();
    final rules = _m.billingRules;
    final invoicing = features.contains(WorkspaceFeature.invoicing);
    final subscriptions =
        invoicing && features.contains(WorkspaceFeature.subscriptionInvoices) && rules.subscriptionAuto;
    final usage = invoicing && features.contains(WorkspaceFeature.usageInvoices) && rules.usageAuto;
    final over = DateTime(today.year, today.month - 1);
    final due = _due(today);
    var issued = 0;
    for (final member in from.customers()) {
      for (final period in subscriptions ? _monthsOf(member, today, due) : const <String>{}) {
        if (await _issue(workspaceId, member, period, NotIssuedKind.subscription)) issued++;
      }
      if (usage && await _issue(workspaceId, member, yearMonth(over.year, over.month), NotIssuedKind.usage)) issued++;
    }
    _close(today, issued);
    return issued;
  }

  /// The months due on [today] with the days in advance of now and, when the last run had fewer, with its days too.
  Set<String> _due(DateTime today) {
    final looked = lookedThrough ?? today;
    final advance = _m.billingRules.subscriptionAdvanceDays;
    final last = _lastAdvance ?? advance;
    return {
      ...demoBillingPeriodsDue(today, advance, looked),
      if (last < advance) ...demoBillingPeriodsDue(today, last, looked),
    };
  }

  /// The months of [member] to issue: those [due], and one refused earlier this month, tried again while the month lasts.
  Set<String> _monthsOf(Member member, DateTime today, Set<String> due) {
    final first = DateTime(today.year, today.month);
    final thisMonth = yearMonth(first.year, first.month);
    // whoever joined after the first gets no invoice for that month by itself
    final thereOnFirst = !(member.joinedAt?.isAfter(first) ?? false);
    return {
      for (final p in due)
        if (p != thisMonth || thereOnFirst) p,
      for (final r in _m.runOverview.notIssued)
        if (r.memberId == member.id && r.kind == NotIssuedKind.subscription && r.period == thisMonth) thisMonth,
    };
  }

  /// Writes the figures of the run of [today] and clears the rows that no longer stand.
  void _close(DateTime today, int issued) {
    final open = [
      for (final r in _m.runOverview.notIssued)
        if (stillOpen(r)) r,
    ];
    final before = _m.runOverview.lastRun;
    // a second run on the same day adds to the figures of that day
    final sameDay = before != null && lookedThrough == today;
    _m.runOverview = BillingRunOverview(
      lastRun: (ranAt: _m.clock(), issued: issued + (sameDay ? before.issued : 0), notIssued: open.length),
      notIssued: open,
      expenses: _m.runOverview.expenses,
      failedRuns: _m.runOverview.failedRuns,
    );
    lookedThrough = today;
    _lastAdvance = _m.billingRules.subscriptionAdvanceDays;
  }

  /// Whether [row] still stands: its invoice is not there, its month is not over and its customer is still billed.
  bool stillOpen(NotIssued row) {
    if (_done(row.memberId, row.period, row.kind)) return false;
    final from = source;
    if (from == null) return true;
    final member = from.customers().where((m) => m.id == row.memberId).firstOrNull;
    if (member == null) return false;
    final today = from.today();
    final oldest = row.kind == NotIssuedKind.usage ? DateTime(today.year, today.month - 1) : today;
    return row.period.compareTo(yearMonth(oldest.year, oldest.month)) >= 0 && _billable(member, row.kind);
  }

  /// Whether [member] is billed for [kind]: a pause ends the subscription, never the use that was made.
  bool _billable(Member member, NotIssuedKind kind) =>
      member.status == MemberStatus.active || (kind == NotIssuedKind.usage && member.status == MemberStatus.paused);

  /// Whether the month has its invoice: of any state for a subscription, one still valid for the use.
  bool _done(String? memberId, String period, NotIssuedKind kind) => _m.invoices.any(
    (i) =>
        i.memberId == memberId &&
        i.period == period &&
        switch (kind) {
          NotIssuedKind.subscription => i.kind == InvoiceKind.subscription || i.kind == InvoiceKind.full,
          NotIssuedKind.usage => !i.isVoided && (i.kind == InvoiceKind.usage || i.kind == InvoiceKind.full),
          _ => false,
        },
  );

  /// Issues one invoice, or keeps why it could not be issued; answers whether it was issued.
  Future<bool> _issue(String workspaceId, Member member, String period, NotIssuedKind what) async {
    final kind = what == NotIssuedKind.usage ? InvoiceKind.usage : InvoiceKind.subscription;
    if (_done(member.id, period, what) || !_billable(member, what)) return false;
    if (!_m.derivedLines(member.id, period).any((l) => lineBelongsTo(l, kind))) return false;
    final missing = await _m.invoiceQueries.invoiceIssueReadiness(
      workspaceId: workspaceId,
      memberId: member.id,
      period: period,
      kind: kind,
    );
    if (missing.isNotEmpty) {
      _keep(member, period, what, _reasonOf(missing), missing);
      return false;
    }
    try {
      await _m.invoiceCommands.createInvoice(workspaceId: workspaceId, memberId: member.id, period: period, kind: kind);
      return true;
    } on PostgrestException catch (e, st) {
      TraceLogger.instance.warn('demo', 'the run could not issue an invoice', error: e, stackTrace: st);
      _keep(member, period, what, NotIssuedReason.refused, [?e.code]);
      return false;
    }
  }

  /// Who has to complete [missing]: the customer, the business, or whoever issues.
  NotIssuedReason _reasonOf(List<String> missing) => missing.every((m) => m.startsWith('buyer_'))
      ? NotIssuedReason.customerDetailsMissing
      : missing.every((m) => m.startsWith('seller_'))
      ? NotIssuedReason.businessDetailsMissing
      : NotIssuedReason.invoiceDetailsMissing;

  /// Keeps one row per customer, month and kind, with the reason of the last try.
  void _keep(Member member, String period, NotIssuedKind what, NotIssuedReason reason, List<String> detail) {
    final row = NotIssued(
      memberId: member.id,
      name: source?.name(member.id) ?? '',
      kind: what,
      subjectId: member.id,
      period: period,
      reason: reason,
      detail: detail,
    );
    final kept = _m.runOverview;
    _m.runOverview = BillingRunOverview(
      lastRun: kept.lastRun,
      notIssued: [
        for (final r in kept.notIssued)
          if (r.id != row.id) r,
        row,
      ],
      expenses: kept.expenses,
      failedRuns: kept.failedRuns,
    );
  }
}
