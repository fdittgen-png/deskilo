// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the invoicing hub's overview: what to invoice for the month before, and what is still open.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider, Provider, WidgetRef;
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/read_to_end.dart';
import '../../../core/text/collation.dart';
import '../../../core/time/clock.dart';
import '../domain/invoice_queries.dart' show LeftMonth;
import '../domain/invoicing_wizard.dart';
import 'invoice_book_providers.dart';
import 'money_workspace_seam.dart';
import 'month_bills_provider.dart';
import 'recorded_invoices.dart';

part 'invoicing_overview_providers.g.dart';

/// One "ready to invoice" row of the invoicing hub: a member with
/// derivable positions for the month and no invoice yet.
/// #4947 -- [kind]: what of the month is still to invoice (the whole month, or the usage after its subscription).
/// [wasMember] is set for somebody who left and still owes the month: until when they were a member, where it is known.
typedef ToInvoiceEntry = ({
  String memberId,
  String name,
  int totalCents,
  InvoiceKind kind,
  ({DateTime? until})? wasMember,
});

/// One OPEN invoice (0067 lifecycle): issued, not voided/replaced and
/// without a match yet — or with a match still awaiting its validation
/// quorum ([pendingMatch]). Only matching closes an invoice.
typedef OpenInvoiceEntry = ({Invoice invoice, InvoiceMatch? pendingMatch});

/// What the invoicing hub shows the issuer (field request: "the user
/// sees what to invoice, what to remind, what has been invoiced").
typedef InvoicingOverview = ({
  String period,
  List<ToInvoiceEntry> toInvoice,
  List<OpenInvoiceEntry> open,

  /// #4946 -- the members whose preview FAILED: never read as "nothing to bill"; while any is listed, [toInvoice] is
  /// incomplete and no total of it is complete.
  Set<String> unchecked,
});

/// yyyy-MM of the month BEFORE [now] — the natural billing moment: a
/// completed month whose positions no longer move.
String previousPeriodOf(DateTime now) {
  final prev = DateTime(now.year, now.month - 1);
  return yearMonth(prev.year, prev.month);
}

/// The invoicing overview (issuers only — callers gate on canIssue).
///
///  * TO INVOICE: every active non-kiosk member, and whoever left and was there in it, whose PREVIOUS month
///    derives positions and has no non-voided invoice covering it.
///  * OPEN: non-voided, non-replaced invoices whose month's LIVE solde
///    (re-derived) is still positive; the live amount is what is shown
///    as outstanding. Legacy invoices without a period fall back to
///    their stored total.
///
/// The provider re-evaluates when the archive changes (issue/void/replace
/// all invalidate invoicesProvider); the bills come from [MonthBills].
@Riverpod(keepAlive: true)
Future<InvoicingOverview> invoicingOverview(Ref ref) async {
  // #4949 -- the month to close is the one before the BUSINESS's today (its own calendar, not the device's), and the
  // overview is read again at the business's midnight and on resume (businessDateOfProvider renews then).
  final today = ref.watch(businessDateOfProvider)(ref.read(clockProvider).now());
  final workspaceId = await currentWorkspaceId(ref);
  final invoices = await ref.watch(shownInvoicesReadProvider);
  if (workspaceId == null) {
    return (
      period: previousPeriodOf(today),
      toInvoice: const <ToInvoiceEntry>[],
      open: const <OpenInvoiceEntry>[],
      unchecked: const <String>{},
    );
  }
  final period = previousPeriodOf(today);
  final (:toInvoice, :unchecked, charges: _) = await _toInvoice(ref, workspaceId, period, invoices);

  final replacedIds = {
    for (final invoice in invoices) ?invoice.replacesInvoiceId,
  };

  // 0067/#504 — the lifecycle is EXPLICIT: an invoice stays open until
  // FULLY settled. A pending match awaits its quorum here; a standing
  // PARTIAL match (under_accepted, remainder not written off) stays
  // open too — the rest is owed until the validated write-off.
  final matches = await ref.watch(invoiceMatchesProvider.future);
  bool stillOpen(InvoiceMatch? match) =>
      match == null ||
      match.pending ||
      (match.settles == MatchResolution.underAccepted &&
          match.writeoffAt == null);
  // #831 — a settled source is documentation under its settlement.
  final fold = ref
      .watch(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.settlementFold);
  final open = [
    for (final invoice in invoices)
      if (!invoice.isVoided &&
          !(fold && invoice.isFolded) &&
          !replacedIds.contains(invoice.id) &&
          stillOpen(matches[invoice.id]))
        (invoice: invoice, pendingMatch: matches[invoice.id]),
  ]..sort((a, b) => a.invoice.issuedAt.compareTo(b.invoice.issuedAt));

  return (period: period, toInvoice: toInvoice, open: open, unchecked: unchecked);
}

/// What a month still has to invoice: the people as the billing assistant lists them, what each of them was charged
/// without the credits beside it (by member, only where there is a charge), and whose bill could not be read.
typedef MonthToInvoice = ({List<ToInvoiceEntry> toInvoice, Map<String, int> charges, Set<String> unchecked});

/// What of a month is still to invoice, as the billing assistant lists it, for a page that asks about one month.
final monthToInvoiceProvider = FutureProvider.autoDispose
    .family<MonthToInvoice, ({String workspaceId, String period})>(
      (ref, month) => readToEnd(
        ref,
        () async => _toInvoice(ref, month.workspaceId, month.period, await ref.watch(invoicesProvider.future)),
      ),
      name: 'monthToInvoiceProvider',
    );

/// What of [period] is still to invoice in the business [workspaceId], member by member and for who left, by name; and
/// whose bill could not be read, never taken for nothing to bill.
Future<MonthToInvoice> _toInvoice(
  Ref ref,
  String workspaceId,
  String period,
  List<Invoice> invoices,
) async {
  final everyone = await ref.watch(workspaceMembersProvider.future);
  final members = everyone
      .where((m) => m.status == MemberStatus.active && !m.isKiosk)
      .toList();
  final names = await ref.watch(memberNamesProvider.future);

  // The bills are kept per person (MonthBills): only the people of whom something is left to invoice and whose bill is
  // not known are asked, in one request. Read, not watched (past the awaits above): the archive is watched here, and
  // whoever drops a kept bill reads this overview again.
  final month = ref.read(monthBillsProvider(workspaceId, period).notifier);
  final bills = await month.read({for (final m in members) m.id: remainingKindOf(invoices, m.id, period)});
  // Who left stands here until their last month is invoiced, named by the same request; who came back is a member.
  // A list without a single person, not even whoever reads it, has nobody who could have left.
  final gone = everyone.isEmpty
      ? const <({LeftMonth person, MonthBill bill})>[]
      : await month.readLeft((id) => remainingKindOf(invoices, id, period));
  final left = [
    for (final g in gone ?? const <({LeftMonth person, MonthBill bill})>[])
      if (!bills.containsKey(g.person.memberId) && members.every((m) => m.id != g.person.memberId)) g,
  ];
  // #4946 -- a person whose bill could not be read is named, never taken for one with nothing to bill.
  final unchecked = {
    for (final MapEntry(key: id, value: bill) in bills.entries) if (!bill.checked) id,
    for (final g in left) if (!g.bill.checked) g.person.memberId,
  };
  // Nobody could say who left: the month is not complete, which an unread member says already.
  if (gone == null && unchecked.isEmpty) unchecked.add(leftUnread);
  final toInvoice = [
    for (final MapEntry(key: id, value: bill) in bills.entries)
      if (bill.line case final line?) (memberId: id, name: names[id] ?? '', totalCents: line.totalCents, kind: line.kind, wasMember: null),
    for (final (:person, :bill) in left)
      if (bill.line case final line?)
        (
          memberId: person.memberId,
          name: person.name,
          totalCents: line.totalCents,
          kind: line.kind,
          wasMember: (until: person.until),
        ),
  ]..sort((a, b) => compareNames(a.name, b.name));
  final charges = {
    for (final MapEntry(key: id, value: bill) in bills.entries)
      if (bill.line case final line? when line.chargesCents > 0) id: line.chargesCents,
    for (final (:person, :bill) in left)
      if (bill.line case final line? when line.chargesCents > 0) person.memberId: line.chargesCents,
  };
  return (toInvoice: toInvoice, charges: charges, unchecked: unchecked);
}

/// Reads a provider once, as a widget and a container both offer it.
typedef ReadOnce = T Function<T>(ProviderListenable<T> provider);

/// #4946 -- Try again on an incomplete month: reads again only the members [overview] could not read, in
/// [workspaceId], in one request; those already read keep their answer.
void retryUncheckedPreviews(
  ReadOnce read,
  void Function(ProviderOrFamily) invalidate,
  String workspaceId,
  InvoicingOverview overview,
) {
  read(monthBillsProvider(workspaceId, overview.period).notifier).forget(overview.unchecked);
  invalidate(invoicingOverviewProvider);
}

/// The overview as it stands now, with the bills of [memberIds] for [period] asked again although they are kept: at the
/// moment they are issued, a charge entered since the review must be seen. One of them that cannot be read fails the
/// whole read, so it never passes for a month that changed.
Future<InvoicingOverview> overviewAtIssue(WidgetRef ref, String workspaceId, String period, List<String> memberIds) async {
  ref.read(monthBillsProvider(workspaceId, period).notifier).forget(memberIds);
  ref.invalidate(invoicingOverviewProvider);
  final now = await ref.read(invoicingOverviewProvider.future);
  // When nobody could say who left, somebody missing from the list is not known to have nothing left to invoice.
  final listed = {for (final e in now.toInvoice) e.memberId};
  final unread = {...now.unchecked, if (now.unchecked.isNotEmpty) ...memberIds.toSet().difference(listed)};
  if (memberIds.any(unread.contains)) throw StateError('a bill of the month was not read');
  return now;
}

/// The least time between two requests for a month whose page is open. A desk where people book all day changes a bill
/// every few seconds, and the page is right to be half a minute behind it; what is issued is read again at that moment.
@visibleForTesting
const monthBillsRest = Duration(seconds: 30);

/// Keeps the month current while a page that shows it is open: once an entry of an account or a booking changed after
/// its bills were read, they are asked for again, at once when the last request is [monthBillsRest] old and otherwise
/// when it will be. The number in the menu does not listen here, so it asks for nothing.
final monthBillsFreshProvider = Provider.autoDispose.family<void, ({String workspaceId, String period})>((ref, month) {
  final sign = ref.watch(billedChangeProvider);
  final bills = monthBillsProvider(month.workspaceId, month.period);
  Timer? due;
  void look() {
    due?.cancel();
    final kept = ref.read(bills);
    final askedAt = kept.askedAt;
    if (askedAt == null || !kept.changedSince(sign)) return;
    final left = monthBillsRest - ref.read(realClockProvider).now().difference(askedAt);
    // Never during a build, which may not change another provider: a timer even when the time has come.
    due = Timer(left.isNegative ? Duration.zero : left, () {
      ref.read(bills.notifier).forgetChanged();
      ref.invalidate(invoicingOverviewProvider);
    });
  }

  // A page under another one or on another tab is not read: it asks when it is seen again. The timer is for the callback,
  // in which no provider may be read.
  ref
    ..onCancel(() => due?.cancel())
    ..onResume(() {
      due?.cancel();
      due = Timer(Duration.zero, look);
    })
    ..onDispose(() => due?.cancel());
  look();
}, name: 'monthBillsFreshProvider');
