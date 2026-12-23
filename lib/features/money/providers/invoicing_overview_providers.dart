// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the invoicing hub's overview: what to invoice for the month before, and what is still open.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:meta/meta.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/text/collation.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/invoicing_wizard.dart';
import 'invoice_book_providers.dart';
import 'money_queries_providers.dart';
import 'money_workspace_seam.dart';
import 'recorded_invoices.dart';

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
  final members = (await ref.watch(workspaceMembersProvider.future))
      .where((m) => m.status == MemberStatus.active && !m.isKiosk)
      .toList();
  final names = await ref.watch(memberNamesProvider.future);

  final replacedIds = {
    for (final invoice in invoices) ?invoice.replacesInvoiceId,
  };

  // #4946 -- each member's month is read once and kept (memberMonthPreview): a retry reads only the failed ones again.
  // Read, not watched (past the awaits above): the archive is watched here, and Try again invalidates this overview with
  // the members it reads again. A kept bill is asked again only when the archive leaves another part of the month to
  // invoice than the part it is of: a payment matched changes no bill.
  Future<MemberMonthPreview> previewOf(Member member) async {
    final kept = memberMonthPreviewProvider(workspaceId, period, member.id);
    final preview = await ref.read(kept.future);
    if (preview.kind == remainingKindOf(invoices, member.id, period) || !ref.mounted) return preview;
    ref.invalidate(kept);
    return ref.read(kept.future);
  }
  ToInvoiceEntry entryOf(Member member, ({int totalCents, InvoiceKind kind}) line) =>
      (memberId: member.id, name: names[member.id] ?? '', totalCents: line.totalCents, kind: line.kind);

  final (:toInvoice, :unchecked) = await _previewAll(members, previewOf, entryOf);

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
  Future<MemberMonthPreview> Function(Member member) previewOf,
  ToInvoiceEntry Function(Member member, ({int totalCents, InvoiceKind kind}) line) entryOf,
) async {
  final toInvoice = <ToInvoiceEntry>[];
  final unchecked = <String>{};
  for (var at = 0; at < members.length; at += previewConcurrency) {
    final batch = members.skip(at).take(previewConcurrency).toList();
    final outcomes = await Future.wait([for (final member in batch) previewOf(member)]);
    for (final (i, preview) in outcomes.indexed) {
      switch (preview) {
        case _MonthPreviewFailed():
          unchecked.add(batch[i].id);
        case _MonthPreviewRead(:final line?):
          toInvoice.add(entryOf(batch[i], line));
        case _MonthPreviewRead():
          break;
      }
    }
  }
  return (toInvoice: toInvoice..sort((a, b) => compareNames(a.name, b.name)), unchecked: unchecked);
}

/// #4946 -- one member's month, as its preview read it: what is still to invoice of it (null: nothing), or a failed
/// read. Never thrown: a failure is kept as an answer, so it is not retried behind the person's back and a retry reads
/// it, and only it, again.
sealed class MemberMonthPreview {
  const MemberMonthPreview(this.kind);

  /// The part of the month that was still to invoice when the bill was asked (null: none); once another part is, the
  /// bill is asked again.
  final InvoiceKind? kind;
}

/// The preview answered: [line] is what of the month is still to invoice, or null when nothing is.
final class _MonthPreviewRead extends MemberMonthPreview {
  const _MonthPreviewRead(super.kind, this.line);
  final ({int totalCents, InvoiceKind kind})? line;
}

/// The preview failed (a timeout, a malformed answer, a refusal): the member is unchecked, never "nothing to bill".
final class _MonthPreviewFailed extends MemberMonthPreview {
  const _MonthPreviewFailed(super.kind);
}

/// #4946 -- [memberId]'s [period] in [workspaceId], read once and kept until another part of the month is left to
/// invoice, changes may have been missed, the business changes, or a retry or the moment of issuing invalidates it:
/// keyed by the workspace, so a read of another workspace never answers this one.
/// #4947 -- what is still to invoice, by the server's rule: a month whose subscription went ahead still lists its
/// usage, and never proposes the subscription again.
@Riverpod(keepAlive: true)
Future<MemberMonthPreview> memberMonthPreview(Ref ref, String workspaceId, String period, String memberId) async {
  await currentWorkspaceId(ref);
  // Read, not watched: the overview compares what is left to invoice each time the archive changes.
  final kind = remainingKindOf(await ref.read(invoicesProvider.future), memberId, period);
  if (kind == null) return const _MonthPreviewRead(null, null);
  try {
    final preview =
        await ref.read(invoiceQueriesProvider).previewInvoice(workspaceId: workspaceId, memberId: memberId, period: period);
    final lines = [for (final l in preview.lines) if (lineBelongsTo(l, kind)) l];
    if (lines.isEmpty) return _MonthPreviewRead(kind, null);
    return _MonthPreviewRead(kind, (
      totalCents: kind == InvoiceKind.full
          ? preview.totalCents
          : lines.fold<int>(0, (sum, l) => sum + l.amountCents + l.taxCents),
      kind: kind,
    ));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('invoicing', 'overview: a member\'s preview failed', error: e, stackTrace: st);
    return _MonthPreviewFailed(kind);
  }
}

/// #4946 -- Try again on an incomplete month: reads again only the members [overview] could not read, in
/// [workspaceId]; those already read keep their answer.
void retryUncheckedPreviews(void Function(ProviderOrFamily) invalidate, String workspaceId, InvoicingOverview overview) =>
    _askAgain(invalidate, workspaceId, overview.period, overview.unchecked);

/// The overview as it stands now, with the bills of [memberIds] for [period] asked again although they are kept: at the
/// moment they are issued, a charge entered since the review must be seen. One of them that cannot be read fails the
/// whole read, so it never passes for a month that changed.
Future<InvoicingOverview> overviewAtIssue(WidgetRef ref, String workspaceId, String period, List<String> memberIds) async {
  _askAgain(ref.invalidate, workspaceId, period, memberIds);
  final now = await ref.read(invoicingOverviewProvider.future);
  if (memberIds.any(now.unchecked.contains)) throw StateError('a bill of the month was not read');
  return now;
}

/// Drops the kept bills of [memberIds] and the overview made of them, so the next read asks for them.
void _askAgain(void Function(ProviderOrFamily) invalidate, String workspaceId, String period, Iterable<String> memberIds) {
  for (final id in memberIds) {
    invalidate(memberMonthPreviewProvider(workspaceId, period, id));
  }
  invalidate(invoicingOverviewProvider);
}
