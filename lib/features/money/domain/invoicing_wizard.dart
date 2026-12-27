// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/text/collation.dart';
import '../../events/domain/workspace_event.dart';
import 'billing_rules.dart';
import 'invoice_balance.dart';
import 'invoice_queries.dart' show LeftMonth;

/// #827 — the invoicing wizard's pure side: which RUN the calendar
/// calls for, which PERIOD and invoice KIND it works on, and the plan of
/// every step derived from what the workspace already holds. Nothing
/// here talks to a server; the screen feeds it providers and runs the
/// existing RPCs on the items it returns.

/// The two moments the finance person sits down: ahead of a month for
/// the subscriptions members pay in advance, and just after a month for
/// the usage, consumption and extra charges that are billed afterwards.
enum WizardRun { startOfMonth, endOfMonth }

/// The steps, in order. [summary] is the last and never "done".
enum WizardStep {
  review,
  issue,
  send,
  remind,
  payments,
  match,
  close,
  summary,
}

/// 'YYYY-MM' of the month after [now].
@visibleForTesting
String wizardNextPeriod(DateTime now) {
  final next = DateTime(now.year, now.month + 1);
  return yearMonth(next.year, next.month);
}

/// 'YYYY-MM' of the month before [now].
@visibleForTesting
String wizardPreviousPeriod(DateTime now) {
  final prev = DateTime(now.year, now.month - 1);
  return yearMonth(prev.year, prev.month);
}

/// The period a run works on: the coming month for subscriptions, the
/// month just finished for usage.
String wizardPeriod(WizardRun run, DateTime now) => switch (run) {
      WizardRun.startOfMonth => wizardNextPeriod(now),
      WizardRun.endOfMonth => wizardPreviousPeriod(now),
    };

/// The invoice kind a run issues.
InvoiceKind wizardKind(WizardRun run) => switch (run) {
      WizardRun.startOfMonth => InvoiceKind.subscription,
      WizardRun.endOfMonth => InvoiceKind.usage,
    };

/// Which run the date calls for: from the subscription advance window
/// before the month turns (never later than the 20th) it is the START
/// run; in the first days of a month it is the END run for the month
/// that just closed; in between, the end run is still the one with
/// work left.
WizardRun suggestedRun(DateTime now, BillingRules rules) {
  final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
  final advanceStart = daysInMonth - rules.subscriptionAdvanceDays;
  final startFrom = advanceStart < 20 ? advanceStart : 20;
  return now.day >= startFrom ? WizardRun.startOfMonth : WizardRun.endOfMonth;
}

/// Whether [line] belongs to [kind]'s document — the server's own split
/// (`invoice_lines_for`, 0142): subscription lines alone, or everything
/// else.
bool lineBelongsTo(InvoiceLine line, InvoiceKind kind) => switch (kind) {
      InvoiceKind.subscription => line.kind == 'subscription',
      InvoiceKind.usage => line.kind != 'subscription',
      InvoiceKind.full || InvoiceKind.settlement => true,
      // #3730 — a kind this app does not know claims no line.
      InvoiceKind.unknown => false,
    };

/// #4947 -- what of [period] is still to invoice for [memberId], by the server's own rule (create_invoice, DKI07: a
/// month's non-voided invoice refuses another of its kind and a full one; a full one refuses every other): the whole
/// month, its usage once its subscription went ahead, its subscription, or nothing. A credit note or a replacement
/// does not reopen a month; a voided invoice does.
InvoiceKind? remainingKindOf(Iterable<Invoice> invoices, String memberId, String period) {
  final covered = {
    for (final i in invoices)
      if (!i.isVoided && i.memberId == memberId && i.period == period) i.kind,
  };
  if (covered.isEmpty) return InvoiceKind.full;
  final subscription = covered.contains(InvoiceKind.subscription);
  final usage = covered.contains(InvoiceKind.usage);
  if (covered.length == 1 && subscription) return InvoiceKind.usage;
  if (covered.length == 1 && usage) return InvoiceKind.subscription;
  return null;
}

/// The part of a month that is still to invoice for somebody who left: [remaining] of their invoices, narrowed to what
/// may be invoiced for them, the whole month or its use alone ([allowed], the server's word).
InvoiceKind? remainingOfLeft(InvoiceKind? remaining, InvoiceKind allowed) {
  if (allowed == InvoiceKind.full) return remaining;
  return remaining == InvoiceKind.full || remaining == allowed ? allowed : null;
}

/// One customer's line of a month to invoice: what is still to invoice of it, and its amount.
typedef MonthLine = ({int totalCents, InvoiceKind kind});

/// #4949 -- what changed between the month a person reviewed and the month as it reads now, for the customers they
/// ticked: the month to close moved ([periodMoved]), or a ticked customer's amount or remaining part changed, or the
/// customer has nothing left to invoice ([changed]). Nothing is issued while either holds: the person reads the month
/// again first.
({bool periodMoved, Set<String> changed}) monthReviewChange({
  required String reviewedPeriod,
  required Map<String, MonthLine> reviewed,
  required String currentPeriod,
  required Map<String, MonthLine> current,
  required Iterable<String> ticked,
}) => (
  periodMoved: reviewedPeriod != currentPeriod,
  changed: {
    for (final id in ticked)
      if (reviewed[id] != current[id]) id,
  },
);

/// #4945 -- the name each customer of [ids] is shown with, identifiable: a name two of them share (the case and the
/// spaces aside) carries what tells them apart -- their e-mail when it is known ([details]), else their place among
/// those sharing it -- so no two selectable rows read the same, on screen or to a screen reader. A blank name stays
/// blank: the row says it needs a name.
Map<String, String> identifiableNames(List<String> ids, String Function(String id) nameOf, Map<String, String> details) {
  String keyOf(String id) => nameOf(id).trim().toLowerCase();
  final sharing = <String, List<String>>{};
  for (final id in ids) {
    if (keyOf(id).isNotEmpty) (sharing[keyOf(id)] ??= []).add(id);
  }
  return {
    for (final id in ids)
      id: switch (sharing[keyOf(id)]) {
        final same? when same.length > 1 =>
          '${nameOf(id).trim()} · ${(details[id] ?? '').trim().isNotEmpty ? details[id]!.trim() : same.indexOf(id) + 1}',
        _ => nameOf(id).trim(),
      },
  };
}

/// One member on the issue step: what would be issued, or what already
/// was.
class WizardIssueItem {
  const WizardIssueItem({
    required this.memberId,
    required this.memberName,
    required this.lines,
    required this.totalCents,
    this.issued,
    this.wasMember,
  });

  final String memberId;
  final String memberName;
  final List<InvoiceLine> lines;
  final int totalCents;

  /// The invoice already covering this member, period and kind — a
  /// second issue would be refused by the server, so the row is done.
  final Invoice? issued;

  /// Until when somebody who left was a member, null for a member.
  final ({DateTime? until})? wasMember;

  bool get done => issued != null;
}

/// The issue plan: every member the previews say has something for the
/// period, split into done and to do. [previews] maps member id to the
/// server's preview (ALL kinds); the lines are narrowed to [kind]. [left] are the people who left and may still be
/// invoiced for the period, each with a bill of their own.
List<WizardIssueItem> issuePlan({
  required Iterable<({String id, String name})> members,
  required Map<String, ({List<InvoiceLine> lines, int totalCents})> previews,
  required List<Invoice> invoices,
  required String period,
  required InvoiceKind kind,
  Iterable<LeftMonth> left = const [],
}) {
  final items = <WizardIssueItem>[];
  final people = [
    for (final m in members) (id: m.id, name: m.name, bill: previews[m.id], wasMember: null),
    for (final l in left) (id: l.memberId, name: l.name, bill: l.bill, wasMember: (until: l.until)),
  ];
  for (final member in people) {
    final issued = invoices
        .where((i) =>
            i.memberId == member.id &&
            i.period == period &&
            !i.isVoided &&
            // #3730 — an invoice of a kind this app does not know may
            // already charge the month: nothing is issued beside it.
            (i.kind == kind ||
                i.kind == InvoiceKind.full ||
                i.kind == InvoiceKind.unknown))
        .firstOrNull;
    final preview = member.bill;
    final lines = [
      for (final l in preview?.lines ?? const <InvoiceLine>[])
        if (lineBelongsTo(l, kind)) l,
    ];
    if (issued == null && lines.isEmpty) continue;
    items.add(WizardIssueItem(
      memberId: member.id,
      memberName: member.name,
      lines: lines,
      totalCents: lines.fold(0, (s, l) => s + l.amountCents),
      issued: issued,
      wasMember: member.wasMember,
    ));
  }
  return items..sort((a, b) => compareNames(a.memberName, b.memberName));
}

/// The invoices a run issued or should have — the send step's list.
List<Invoice> issuedForRun(List<Invoice> invoices, String period, InvoiceKind kind) =>
    [
      for (final i in invoices)
        if (i.period == period &&
            !i.isVoided &&
            (i.kind == kind || i.kind == InvoiceKind.full))
          i,
    ]..sort((a, b) => compareNames(a.memberName, b.memberName));

/// Open = issued, positive, not voided, not folded into a settlement,
/// not itself paid (a confirmed match closes it).
List<Invoice> openInvoicesOf(
  List<Invoice> invoices,
  Map<String, InvoiceMatch> matches,
) =>
    [
      for (final i in invoices)
        if (!i.isVoided &&
            i.totalCents > 0 &&
            i.settledByInvoiceId == null &&
            i.kind != InvoiceKind.settlement &&
            !_closed(i, invoices, matches))
          i,
    ];

/// #4860 — closed as [invoiceLifecycleOf] says it: taken back by its credit
/// notes, or by a CONFIRMED match (a status this app does not know never
/// closes an invoice) paid, alone or with a credit note, or partly paid with
/// its remainder cancelled (nothing is owed on it any more).
bool _closed(Invoice invoice, List<Invoice> all, Map<String, InvoiceMatch> matches) {
  final match = matches[invoice.id];
  return switch (invoiceLifecycleOf(invoice, match, all: all, matches: matches)) {
    InvoiceLifecycle.credited => true,
    InvoiceLifecycle.paid ||
    InvoiceLifecycle.settledWithCredit ||
    InvoiceLifecycle.remainderCancelled => match?.standing == MatchStatus.confirmed,
    _ => false,
  };
}

/// A reminder the rules say is due: #4860 — exactly a line of the reminder
/// queue the invoicing home counts under "Share reminders by hand"
/// (`reminderQueueOf`), read back as its invoice.
class WizardRemindItem {
  const WizardRemindItem({required this.invoice, required this.level});
  final Invoice invoice;
  final int level;
}

/// Payments members declared that still wait for a decision.
List<WorkspaceEvent> pendingPayments(List<WorkspaceEvent> events) => [
      for (final e in events)
        if (e.type == EventType.payment && e.status == EventStatus.pending) e,
    ]..sort((a, b) => a.createdAt.compareTo(b.createdAt));

/// How the close step groups what is still open for one member.
class WizardCloseGroup {
  const WizardCloseGroup({
    required this.memberId,
    required this.memberName,
    required this.open,
    required this.partial,
  });

  final String memberId;
  final String memberName;

  /// Open, unmatched invoices — two or more can be regrouped into one.
  final List<Invoice> open;

  /// Invoices with a standing partial payment — a write-off closes the
  /// remainder.
  final List<Invoice> partial;

  bool get canSettle => open.length >= 2;
}

/// The close plan: per member, what can be regrouped and what can be
/// written off; plus the credit notes waiting for a refund.
({List<WizardCloseGroup> groups, List<Invoice> refunds}) closePlan({
  required List<Invoice> invoices,
  required Map<String, InvoiceMatch> matches,
}) {
  final byMember = <String, WizardCloseGroup>{};
  for (final invoice in openInvoicesOf(invoices, matches)) {
    final match = matches[invoice.id];
    if (match?.pending ?? false) continue;
    final group = byMember[invoice.memberId] ??
        WizardCloseGroup(
          memberId: invoice.memberId,
          memberName: invoice.memberName,
          open: [],
          partial: [],
        );
    if (match != null) {
      group.partial.add(invoice);
    } else {
      group.open.add(invoice);
    }
    byMember[invoice.memberId] = group;
  }
  final refunds = [
    for (final i in invoices)
      if (switch (matches[i.id]) {
            null => true,
            final m => m.settles == MatchResolution.refunded && !m.pending,
          } &&
          creditNoteRefundDueCents(i, all: invoices, matches: matches) > 0) i,
  ];
  final groups = byMember.values
      .where((g) => g.canSettle || g.partial.isNotEmpty)
      .toList()
    ..sort((a, b) => compareNames(a.memberName, b.memberName));
  return (groups: groups, refunds: refunds);
}

/// What one run did — the summary's numbers, counted as the person
/// acts, never re-derived (a payment validated here is one more even
/// when the list behind refreshes).
class WizardTally {
  const WizardTally({
    this.issued = 0,
    this.shared = 0,
    this.reminded = 0,
    this.paymentsDecided = 0,
    this.paymentsRegistered = 0,
    this.matched = 0,
    this.settled = 0,
    this.writeoffs = 0,
    this.refunds = 0,
  });

  final int issued;
  final int shared;
  final int reminded;
  final int paymentsDecided;
  final int paymentsRegistered;
  final int matched;
  final int settled;
  final int writeoffs;
  final int refunds;

  WizardTally copyWith({
    int? issued,
    int? shared,
    int? reminded,
    int? paymentsDecided,
    int? paymentsRegistered,
    int? matched,
    int? settled,
    int? writeoffs,
    int? refunds,
  }) =>
      WizardTally(
        issued: issued ?? this.issued,
        shared: shared ?? this.shared,
        reminded: reminded ?? this.reminded,
        paymentsDecided: paymentsDecided ?? this.paymentsDecided,
        paymentsRegistered: paymentsRegistered ?? this.paymentsRegistered,
        matched: matched ?? this.matched,
        settled: settled ?? this.settled,
        writeoffs: writeoffs ?? this.writeoffs,
        refunds: refunds ?? this.refunds,
      );

  int get total =>
      issued +
      shared +
      reminded +
      paymentsDecided +
      paymentsRegistered +
      matched +
      settled +
      writeoffs +
      refunds;
}

/// The wizard's session state: the run, where the person is, what was
/// done. Kept alive across the steps and the sheets they open.
class WizardState {
  const WizardState({
    this.run = WizardRun.endOfMonth,
    this.step = WizardStep.review,
    this.tally = const WizardTally(),
    this.visited = const {WizardStep.review},
  });

  final WizardRun run;
  final WizardStep step;
  final WizardTally tally;
  final Set<WizardStep> visited;

  WizardState copyWith({
    WizardRun? run,
    WizardStep? step,
    WizardTally? tally,
    Set<WizardStep>? visited,
  }) =>
      WizardState(
        run: run ?? this.run,
        step: step ?? this.step,
        tally: tally ?? this.tally,
        visited: visited ?? this.visited,
      );
}
