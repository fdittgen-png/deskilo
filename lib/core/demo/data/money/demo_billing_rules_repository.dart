// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/app_failure_from.dart';
import 'package:deskilo/core/demo/data/workspace_status_computation.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/billing_rules_repository.dart';
import 'package:deskilo/features/money/domain/workspace_status.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../book_profile_repository.dart' show demoDayOf;
import '../demo_money.dart';

/// #2591 — the demo's billing rules, the repartition rule and the workspace
/// status, answered from one space's in-memory money store
/// ([DemoMoney]); every other port of that space reads and writes the
/// same store.
class DemoBillingRules implements BillingRulesRepository {
  DemoBillingRules(this._m);

  final DemoMoney _m;

  @override
  Future<BillingRules> fetchBillingRules(String workspaceId) async =>
      _m.billingRules;

  @override
  Future<WorkspaceStatus> fetchWorkspaceStatus(
    String workspaceId,
    String from,
    String to,
  ) async => _m.status ?? demoWorkspaceStatus(_m, from, to);

  @override
  Future<RepartitionRule> fetchRepartitionRule(String workspaceId) async =>
      _m.repartitionRule;

  @override
  Future<void> setRepartitionRule(
    String workspaceId,
    RepartitionRule rule,
  ) async {
    _m.repartitionRule = rule;
  }

  @override
  Future<void> setBillingRules(String workspaceId, BillingRules rules, {required BillingRules read}) async {
    // #4674 — as the server: rules changed since they were read are refused, a repeat of the same save is no change.
    if (_m.billingRules == rules) return;
    if (_m.billingRules != read) {
      throw const PostgrestException(message: 'the billing rules changed since they were read', code: DkCode.dk409);
    }
    _m.billingRules = rules;
  }

  /// Starts the run of the store and answers how many invoices it issued.
  @override
  Future<int> sweepBillingInvoices(String workspaceId) {
    _m.billingSweeps.add(workspaceId);
    return _m.billingRun.run(workspaceId);
  }

  /// #3633 — the Demo's studio holds no monthly subscription yet (its use case comes with the products editor).
  @override
  Future<int> sweepSessionSubscriptions(String workspaceId) async => 0;

  /// The store's overview without the rows whose invoice is there now, as the server leaves them out.
  @override
  Future<BillingRunOverview> fetchRunOverview(String workspaceId) async {
    final kept = _m.runOverview;
    return BillingRunOverview(
      lastRun: kept.lastRun,
      notIssued: [for (final r in kept.notIssued) if (_m.billingRun.stillOpen(r)) r],
      expenses: kept.expenses,
      failedRuns: kept.failedRuns,
    );
  }
}

/// One customer as the run sees them: here since when, and whether the part of a month may be invoiced to them.
typedef DemoBilledCustomer = ({
  String id,
  DateTime? joinedAt,
  bool Function(String period, InvoiceKind kind) billable,
});

/// What the run reads beside the money: the customers of the business, whoever left included, with their names, the day in its calendar, and which
/// of the two invoices its features let it issue.
typedef DemoBillingRunSource = ({
  List<DemoBilledCustomer> Function() customers,
  String Function(String memberId) name,
  DateTime Function() today,
  ({bool subscriptions, bool usage}) Function() issues,
});

/// The months whose subscription is due on [today]: the next month from its day on, the current one when its day lies after
/// [lookedThrough], the last day a run looked at. Never a month of the past.
@visibleForTesting
List<String> demoBillingPeriodsDue(DateTime today, int advanceDays, DateTime lookedThrough) {
  DateTime dayOf(DateTime first) => DateTime(first.year, first.month, first.day - advanceDays);
  final current = DateTime(today.year, today.month);
  final next = DateTime(today.year, today.month + 1);
  return [
    if (dayOf(current).isAfter(lookedThrough)) yearMonth(current.year, current.month),
    if (!today.isBefore(dayOf(next))) yearMonth(next.year, next.month),
  ];
}

/// The run that issues a business's invoices by itself, in the Demo, by the rule of the server (billing_periods_due,
/// billing_business_run): a month's subscription from its day on, the days in advance counted from the first of the month;
/// a day the run missed made up while the month lasts; once per customer and month; and what could not be issued kept with
/// the reason and tried again until the invoice is there. The Demo has no night, so the run takes place when the app starts
/// it, and it issues the use of the month that is over as it does for a person who starts it. A use of zero is not issued:
/// the Demo's invoices hold at least one line.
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
    final issues = from.issues();
    final rules = _m.billingRules;
    final subscriptions = issues.subscriptions && rules.subscriptionAuto;
    final usage = issues.usage && rules.usageAuto;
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
  Set<String> _monthsOf(DemoBilledCustomer member, DateTime today, Set<String> due) {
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
      lastRun: (ranAt: _m.clock(), day: today, issued: issued + (sameDay ? before.issued : 0), notIssued: open.length),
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
    return row.period.compareTo(yearMonth(oldest.year, oldest.month)) >= 0 && _billable(member, row.period, row.kind);
  }

  /// Whether [member] is billed for [kind] in [period]: a month they were there in, and its subscription only when they were
  /// not in a pause on its first day.
  bool _billable(DemoBilledCustomer member, String period, NotIssuedKind kind) =>
      member.billable(period, kind == NotIssuedKind.usage ? InvoiceKind.usage : InvoiceKind.subscription);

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
  Future<bool> _issue(String workspaceId, DemoBilledCustomer member, String period, NotIssuedKind what) async {
    final kind = what == NotIssuedKind.usage ? InvoiceKind.usage : InvoiceKind.subscription;
    if (_done(member.id, period, what) || !_billable(member, period, what)) return false;
    if (_m.invoiceCommands.monthLines(member.id, period, kind).isEmpty) return false;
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
    } on Object catch (e, st) {
      TraceLogger.instance.warn('demo', 'the run could not issue an invoice', error: e, stackTrace: st);
      if (appFailureFrom(e) case Refusal(:final code)) {
        _keep(member, period, what, NotIssuedReason.refused, [?code]);
      } else {
        _keep(member, period, what, NotIssuedReason.serverFault, const []);
      }
      return false;
    }
  }

  /// Who has to complete [missing]: the customer, the business, or whoever issues.
  NotIssuedReason _reasonOf(List<String> missing) => missing.every((m) => m.startsWith('buyer_'))
      ? NotIssuedReason.customerDetailsMissing
      : missing.every((m) => m.startsWith('seller_'))
      ? NotIssuedReason.businessDetailsMissing
      : NotIssuedReason.invoiceDetailsMissing;

  /// Writes what the run of [ranAt] left behind before the Demo starts: the subscription of [memberId] in [period], which
  /// lacks [missing]. The day is looked at, so opening the app issues nothing that was not due since.
  void seedRefused(String memberId, String period, List<String> missing, {required DateTime ranAt}) {
    final from = source!;
    lookedThrough = from.today();
    final customer = from.customers().firstWhere((c) => c.id == memberId);
    _keep(customer, period, NotIssuedKind.subscription, _reasonOf(missing), missing);
    _m.runOverview = BillingRunOverview(
      lastRun: (ranAt: ranAt, day: demoDayOf(ranAt), issued: 0, notIssued: _m.runOverview.notIssued.length),
      notIssued: _m.runOverview.notIssued,
    );
  }

  /// Keeps one row per customer, month and kind, with the reason of the last try.
  void _keep(
    DemoBilledCustomer member,
    String period,
    NotIssuedKind what,
    NotIssuedReason reason,
    List<String> detail,
  ) {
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
