// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the runs that issue invoices by themselves did last, and what they could not make (`billing_run_overview_v1`).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// What a run makes by itself for one customer.
enum NotIssuedKind {
  subscription('subscription'),
  usage('usage'),
  studioSubscription('studio_subscription'),
  roomHire('room_hire'),
  expenseSchedule('expense_schedule'),
  invoiceRun('invoice_run'),

  /// A kind a newer server sent: the row stays, worded plainly.
  unknown('');

  const NotIssuedKind(this.wire);

  /// The word the server sends.
  final String wire;

  /// [raw] as this app reads it; a word it does not know is [unknown].
  static NotIssuedKind fromWire(String raw) =>
      values.firstWhere((k) => k != unknown && k.wire == raw, orElse: () => unknown);
}

/// Why a run could not make something.
enum NotIssuedReason {
  approvalRequired('approval_required'),
  issuingClosed('issuing_closed'),
  businessDetailsMissing('business_details_missing'),
  customerDetailsMissing('customer_details_missing'),
  vatNumberUnverified('vat_number_unverified'),
  invoiceDetailsMissing('invoice_details_missing'),
  refused('refused'),
  serverFault('server_fault'),

  /// A reason a newer server sent: the row stays, worded plainly.
  unknown('');

  const NotIssuedReason(this.wire);

  /// The word the server sends.
  final String wire;

  /// [raw] as this app reads it; a word it does not know is [unknown].
  static NotIssuedReason fromWire(String raw) =>
      values.firstWhere((r) => r != unknown && r.wire == raw, orElse: () => unknown);
}

/// One thing a run could not make: for whom, which month, what it is and why.
class NotIssued {
  const NotIssued({
    required this.memberId,
    required this.name,
    required this.kind,
    required this.subjectId,
    required this.period,
    required this.reason,
    this.detail = const [],
  });

  /// Reads one row of the server's answer.
  factory NotIssued.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, context: 'billing_run_overview.row');
    return NotIssued(
      memberId: r.stringOrNull('member_id'),
      name: r.stringOr('name'),
      kind: NotIssuedKind.fromWire(r.stringOr('kind')),
      subjectId: r.stringOr('subject_id'),
      period: r.stringOr('period'),
      reason: NotIssuedReason.fromWire(r.stringOr('code')),
      detail: r.strings('detail'),
    );
  }

  /// The customer; null when the whole run of the business failed.
  final String? memberId;
  final String name;
  final NotIssuedKind kind;

  /// What is tried again: the customer, the studio subscription or the planned expense.
  final String subjectId;

  /// The month, 'YYYY-MM'.
  final String period;
  final NotIssuedReason reason;

  /// The missing details by the server's words, or the code of the error.
  final List<String> detail;

  /// Names the row in a list: one per kind, subject and month.
  String get id => '${kind.name}-$subjectId-$period';
}

/// When the last run was and how many invoices it issued and could not issue that day. [day] is the one the business had
/// then, as the invoices of that run carry it; [ranAt] is real time, which a business on a chosen date does not follow.
typedef BillingRun = ({DateTime ranAt, DateTime? day, int issued, int notIssued});

/// The last run and everything the runs could not make.
class BillingRunOverview {
  const BillingRunOverview({
    this.lastRun,
    this.notIssued = const [],
    this.expenses = const [],
    this.failedRuns = const [],
  });

  /// Reads the server's answer.
  factory BillingRunOverview.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, context: 'billing_run_overview');
    List<NotIssued> rows(String key) => [
      for (final row in r.listOrAbsent(key)) NotIssued.fromJson((row! as Map).cast<String, Object?>()),
    ];
    final run = r.objectOrNull('last_run');
    return BillingRunOverview(
      lastRun: run == null
          ? null
          : (ranAt: run.dateTime('ran_at'), day: run.dateTimeOrNull('looked_through'), issued: run.integer('issued'), notIssued: run.integer('not_issued')),
      notIssued: rows('not_issued'),
      expenses: rows('expenses'),
      failedRuns: rows('failed_runs'),
    );
  }

  /// Nothing ran yet and nothing is missing.
  static const none = BillingRunOverview();

  /// Null before the first run.
  final BillingRun? lastRun;

  /// The invoices that were not issued.
  final List<NotIssued> notIssued;

  /// The planned expenses that were not entered; empty for whoever may not read them.
  final List<NotIssued> expenses;

  /// The runs that failed for the whole business.
  final List<NotIssued> failedRuns;

  /// How many planned expenses and runs did not go through: said apart from the invoices, never added to them.
  int get notThrough => expenses.length + failedRuns.length;

  /// Whether nothing at all is missing.
  bool get isEmpty => notIssued.isEmpty && expenses.isEmpty && failedRuns.isEmpty;
}

/// What "To do" counts of the runs: the invoices, and apart from them the planned expenses and whole runs.
typedef RunsToLookAt = ({int notIssued, int notThrough});

/// The rows of [rows] that "Invoice the month" does not already count: a customer in [monthCustomers] stands there for
/// [monthPeriod], with the reason and in one go with the others.
List<NotIssued> notIssuedBesideMonth(
  Iterable<NotIssued> rows, {
  required String? monthPeriod,
  required Set<String> monthCustomers,
}) => [
  for (final r in rows)
    if (r.period != monthPeriod || !monthCustomers.contains(r.memberId)) r,
];
