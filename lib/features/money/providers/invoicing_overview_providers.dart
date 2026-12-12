// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the invoicing hub's overview: what to invoice for the month before, and what is still open.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/text/collation.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/invoicing_wizard.dart';
import 'invoice_book_providers.dart';
import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';

part 'invoicing_overview_providers.g.dart';

/// One "ready to invoice" row of the invoicing hub: a member with
/// derivable positions for the month and no invoice yet.
/// #4947 -- [kind]: what of the month is still to invoice (the whole month, or the usage after its subscription).
typedef ToInvoiceEntry = ({String memberId, String name, int totalCents, InvoiceKind kind});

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

/// #4946 -- how many previews are read at once: a business of 250 members is read eight at a time, not 250 at once.
@visibleForTesting
const previewConcurrency = 8;

/// yyyy-MM of the month BEFORE [now] — the natural billing moment: a
/// completed month whose positions no longer move.
String previousPeriodOf(DateTime now) {
  final prev = DateTime(now.year, now.month - 1);
  return yearMonth(prev.year, prev.month);
}

/// The invoicing overview (issuers only — callers gate on canIssue).
///
///  * TO INVOICE: every active non-kiosk member whose PREVIOUS month
///    derives positions and has no non-voided invoice covering it.
///  * OPEN: non-voided, non-replaced invoices whose month's LIVE solde
///    (re-derived) is still positive; the live amount is what is shown
///    as outstanding. Legacy invoices without a period fall back to
///    their stored total.
///
/// Derivations run in parallel; the provider re-evaluates when the
/// archive changes (issue/void/replace all invalidate invoicesProvider).
@Riverpod(keepAlive: true)
Future<InvoicingOverview> invoicingOverview(Ref ref) async {
  // #4949 -- the month to close is the one before the BUSINESS's today (its own calendar, not the device's), and the
  // overview is read again at the business's midnight and on resume (businessDateOfProvider renews then).
  final today = ref.watch(businessDateOfProvider)(ref.read(clockProvider).now());
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  final invoices = await ref.watch(invoicesProvider.future);
  if (workspace == null) {
    return (
      period: previousPeriodOf(today),
      toInvoice: const <ToInvoiceEntry>[],
      open: const <OpenInvoiceEntry>[],
      unchecked: const <String>{},
    );
  }
  final repo = ref.read(invoiceQueriesProvider);
  final period = previousPeriodOf(today);
  final members = (await ref.watch(workspaceMembersProvider.future))
      .where((m) => m.status == MemberStatus.active && !m.isKiosk)
      .toList();
  final names = await ref.watch(memberNamesProvider.future);

  final replacedIds = {
    for (final invoice in invoices) ?invoice.replacesInvoiceId,
  };

  // #4947 -- what each member still owes the month, by the server's rule: a month whose subscription went ahead
  // still lists its usage, and never proposes the subscription again.
  Future<ToInvoiceEntry?> entryOf(Member member) async {
    final kind = remainingKindOf(invoices, member.id, period);
    if (kind == null) return null;
    final preview = await repo.previewInvoice(workspaceId: workspace.id, memberId: member.id, period: period);
    final lines = [for (final l in preview.lines) if (lineBelongsTo(l, kind)) l];
    if (lines.isEmpty) return null;
    return (
      memberId: member.id,
      name: names[member.id] ?? '',
      totalCents: kind == InvoiceKind.full
          ? preview.totalCents
          : lines.fold<int>(0, (sum, l) => sum + l.amountCents + l.taxCents),
      kind: kind,
    );
  }

  final (:toInvoice, :unchecked) = await _previewAll(members, entryOf);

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

/// #4946 -- every member's entry, [previewConcurrency] at a time: a member whose preview fails does not sink the hub,
/// and is listed in `unchecked`, never read as a member with nothing to bill.
Future<({List<ToInvoiceEntry> toInvoice, Set<String> unchecked})> _previewAll(
  List<Member> members,
  Future<ToInvoiceEntry?> Function(Member member) entryOf,
) async {
  final toInvoice = <ToInvoiceEntry>[];
  final unchecked = <String>{};
  for (var at = 0; at < members.length; at += previewConcurrency) {
    final batch = members.skip(at).take(previewConcurrency).toList();
    final outcomes = await Future.wait([
      for (final member in batch)
        entryOf(member).then<(ToInvoiceEntry?, bool)>((e) => (e, false), onError: (Object e, StackTrace st) {
          TraceLogger.instance.warn('invoicing', 'overview: a member\'s preview failed', error: e, stackTrace: st);
          return (null, true);
        }),
    ]);
    for (final (i, (entry, failed)) in outcomes.indexed) {
      if (failed) unchecked.add(batch[i].id);
      if (entry != null) toInvoice.add(entry);
    }
  }
  return (toInvoice: toInvoice..sort((a, b) => compareNames(a.name, b.name)), unchecked: unchecked);
}
