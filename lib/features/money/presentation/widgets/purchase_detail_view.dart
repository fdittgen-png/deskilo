// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_approval_reads.dart';
import '../../domain/purchase_status.dart';
import '../../providers/purchase_providers.dart';
import '../purchase_order_stock_seam.dart';
import 'purchase_approval_evidence.dart';
import 'purchase_bank_lines_section.dart';
import 'purchase_bill_state.dart';
import 'purchase_category_detail.dart';
import 'purchase_claims.dart';
import 'purchase_decision_section.dart';
import 'purchase_exchange_rate.dart';
import 'purchase_labels.dart';
import 'purchase_line_match_section.dart';
import 'purchase_link_inbox.dart';
import 'purchase_recurring_offer.dart';
import 'purchase_status_chips.dart';
import 'supplier_credit_note_links.dart';
import 'supplier_credit_note_opener.dart';

/// The document [purchaseId] as the page shows it; null while it is read.
PurchaseDetail? shownPurchaseDetail(WidgetRef ref, String workspaceId, String purchaseId) => ref
    .watch(purchaseDetailProvider((workspaceId: workspaceId, purchaseId: purchaseId)))
    .shownRead(keep: ref.watch(keepsShownPeopleProvider))
    .value;

/// The scrolling body of a document: a sheet with its title and its close button, or the plain body of a page whose bar
/// has them.
class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.title, required this.children});

  /// Null on a page with a bar of its own.
  final String? title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => switch (title) {
    final said? => SheetShell(title: said, children: children),
    null => SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl).copyWith(
        bottom: MediaQuery.viewPaddingOf(context).bottom + AppSpacing.xl,
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    ),
  };
}

/// One purchase document as the server read it.
class PurchaseDetailView extends ConsumerWidget {
  const PurchaseDetailView({
    required this.workspaceId,
    required this.purchaseId,
    required this.canPay,
    required this.canCapture,
    required this.canDecide,
    this.approval,
    this.notice,
    this.titled = true,
    super.key,
  });

  final String workspaceId;
  final String purchaseId;
  final bool canPay;
  final bool canCapture;
  final bool canDecide;
  final PurchaseApprovalDetail? approval;

  /// Why the step before this page was refused, in words.
  final String? notice;

  /// Whether the document carries its title and its way out; false on a page whose bar has both.
  final bool titled;

  /// Records the credit note of the bill [detail]; the server names a rule only to who may record one.
  VoidCallback? _creditOf(BuildContext context, PurchaseDetail detail) => canCapture && detail.creditNoteRule != null
      ? () => recordSupplierCreditNote(context, workspaceId, billId: purchaseId)
      : null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final detail = approval?.detail ?? shownPurchaseDetail(ref, workspaceId, purchaseId);
    if (detail == null) {
      return _DetailBody(
        title: titled ? l10n.purchasesTitle : null,
        children: const [LoadingView()],
      );
    }
    final s = detail.summary;
    final money = appFormatOf(context).moneyIn(s.currency);
    final supplier = detail.supplierName == null
        ? l10n.purchasesNoSupplier
        : '${detail.supplierNumber} · ${detail.supplierName}';
    final isBill = s.kind == PurchaseKind.bill;
    // What a held bill waits for stands with its state; below are only its payments and credit notes.
    final claims = [
      for (final o in detail.obligations)
        if (!isBill || !o.releasable || o.allocations.isNotEmpty) o,
    ];
    final onCredit = _creditOf(context, detail);
    return _DetailBody(
      title: titled ? purchaseTitle(l10n, detail) : null,
      children: [
        const SizedBox(height: AppSpacing.sm),
        PurchaseNotice(notice),
        if (isBill) PurchaseBillStateLine(workspaceId: workspaceId, detail: detail),
        PurchaseStatusChips(workspaceId: workspaceId, detail: detail),
        if (s.state == PurchaseState.draft &&
            s.kind != PurchaseKind.memberReceipt)
          Text(l10n.purchasesDraftNote),
        if (s.legacy) Text(l10n.purchasesLegacyTag),
        if (approval case final scoped?) ...[
          const PurchaseApprovalEvidenceNote(), // #5002
          ApprovalExchangeRateTile(fx: scoped.fx),
        ],
        PurchaseDecisionSection(workspaceId: workspaceId, detail: detail, canCapture: canCapture, canDecide: canDecide, closeOnDecision: approval != null),
        if (isBill)
          for (final o in detail.obligations)
            PurchaseClaimSteps(workspaceId: workspaceId, claim: o, canPay: canPay, canRelease: canDecide, onCredit: onCredit),
        SupplierCreditNoteLinks(workspaceId: workspaceId, detail: detail, canDecide: canDecide),
        PurchaseLineMatchSection(workspaceId: workspaceId, bill: s, canCapture: canCapture, canDecide: canDecide), // #4964
        PurchaseBankLinesSection(workspaceId: workspaceId, purchaseId: purchaseId), // #5201
        PurchaseRecurringOffer(workspaceId: workspaceId, detail: detail), // #5203 -- this comes back every month
        // #4173 — the goods put away against this bill's order, each opening its movement.
        ?ref.watch(purchaseOrderStockSeamProvider)?.goodsOfDocument(context, ref, workspaceId: workspaceId, kind: 'bill', id: purchaseId),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.labelWithValue(l10n.purchasesSupplier, supplier)),
        // a bill's number and its due day while it is to pay stand at the top already
        if (s.reference.isNotEmpty && !isBill)
          Text(l10n.labelWithValue(l10n.purchasesReference, s.reference)),
        PurchaseCategoryDetail(workspaceId: workspaceId, detail: detail, canCapture: canCapture),
        if (detail.dueOn != null && !(isBill && billStateOf(s, detail.obligations).kind == BillStateKind.toPay))
          Text(
            l10n.purchasesDueOn(
              appFormatOf(context).dates(DateShape.date).format(detail.dueOn!),
            ),
          ),
        const SizedBox(height: AppSpacing.lg),
        Text(l10n.purchasesLines, style: theme.textTheme.titleSmall),
        for (final line in detail.lines)
          ListTile(
            key: ValueKey('purchase-line-${line.lineNo}'),
            contentPadding: EdgeInsets.zero,
            title: Text(line.description),
            subtitle: Text(
              [
                if (line.taxStated)
                  money.formatMinor(line.taxCents!)
                else
                  l10n.purchasesTaxNotStated,
                // #2573 — what it is for and where its cost belongs.
                purchasePurposeLabel(l10n, line.purpose),
                if (line.placeName.isNotEmpty) line.placeName,
              ].join(' · '),
            ),
            trailing: Text(money.formatMinor(line.grossCents)),
          ),
        Text(
          l10n.labelWithValue(l10n.purchasesTotal, money.formatMinor(detail.grossCents)),
          key: const ValueKey('purchase-total'),
        ),
        // Another currency than the space's: the rate the books read it at.
        if (approval == null)
          PurchaseExchangeRateTile(
            workspaceId: workspaceId,
            summary: s,
            canEdit: canCapture || canDecide,
          ),
        if (detail.taxPartial && detail.lines.any((l) => l.taxStated))
          Text(l10n.purchasesTaxPartial),
        if (claims.isNotEmpty)
          PurchaseClaimsSection(
            workspaceId: workspaceId,
            claims: claims,
            canPay: canPay,
            canRelease: canDecide,
            stepsAbove: isBill,
            onCredit: onCredit,
          ),
        // #2573 — a received supplier invoice as its evidence.
        if (canCapture &&
            s.state != PurchaseState.rejected &&
            s.state != PurchaseState.cancelled)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              key: const ValueKey('purchase-link-inbox'),
              onPressed: () =>
                  showLinkInboxDialog(context, workspaceId, detail),
              icon: const Icon(Icons.link),
              label: Text(l10n.purchaseLinkInbox),
            ),
          ),
        if (detail.sources.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.lg),
          Text(l10n.purchasesEvidence, style: theme.textTheme.titleSmall),
          for (final src in detail.sources)
            ListTile(
              key: ValueKey('purchase-source-${src.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                src.fromInbox
                    ? l10n.purchasesSourceInbox(src.reference)
                    : l10n.purchasesSourceExpense,
              ),
            ),
        ],
      ],
    );
  }
}
