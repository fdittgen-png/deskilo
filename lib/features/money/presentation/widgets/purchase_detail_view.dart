// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/features/enabled_feature_keys.dart';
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
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../../providers/purchase_order_providers.dart';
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
import 'purchase_new_account.dart';
import 'purchase_recurring_offer.dart';
import 'purchase_status_chips.dart';
import 'purchase_withdrawal_links.dart';
import 'supplier_credit_note_applied.dart';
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

  /// Whether the reader may still change something on [detail]: a withdrawn bill and its withdrawal stay as they are.
  bool _editable(PurchaseDetail detail) => canCapture && detail.summary.withdrawal == null;

  /// Records the credit note of the bill [detail]; the server names a rule only to who may record one.
  VoidCallback? _creditOf(BuildContext context, PurchaseDetail detail) => _editable(detail) && detail.creditNoteRule != null
      ? () => recordSupplierCreditNote(context, workspaceId, billId: purchaseId)
      : null;

  /// Whether goods can have been put away against [detail]: it charges an order, or a line of it is for the stock.
  bool _hasGoods(WidgetRef ref, PurchaseDetail detail) {
    if (detail.summary.kind != PurchaseKind.bill) return false;
    if (detail.lines.any((l) => l.serviceId != null || l.purpose == PurchasePurpose.stock)) return true;
    if (!featureOn(ref.watch(enabledFeatureKeysProvider), purchaseOrdersKey, byDefault: false)) return false;
    return ref.watch(billMatchProvider((workspaceId: workspaceId, purchaseId: purchaseId, currency: detail.summary.currency))).value?.of != null; // empty-ok: an unread order adds nothing here, its own section says so
  }

  /// The claims told below the lines. What a held bill waits for stands with its state: it is told here only once
  /// something was paid or credited on it. On a withdrawn bill nobody paid or credited anything.
  List<PurchaseObligation> _claimsBelow(PurchaseDetail detail) => [
    for (final o in detail.obligations)
      if (detail.summary.withdrawal == null)
        if (detail.summary.kind != PurchaseKind.bill || !o.releasable || o.allocations.isNotEmpty) o,
  ];

  /// The supplier of [detail], its reference, its category and its due day, as far as they do not stand at the top.
  List<Widget> _facts(BuildContext context, PurchaseDetail detail) {
    final l10n = context.l10n;
    final s = detail.summary;
    final isBill = s.kind == PurchaseKind.bill;
    final supplier = switch ((detail.supplierNumber, detail.supplierName)) {
      (_, null) => l10n.purchasesNoSupplier,
      (null || '', final name?) => name,
      (final number?, final name?) => '$number · $name',
    };
    return [
      Text(l10n.labelWithValue(l10n.purchasesSupplier, supplier)),
      // a bill's number and its due day while it is to pay stand at the top already
      if (s.reference.isNotEmpty && !isBill && !s.withdraws)
        Text(l10n.labelWithValue(l10n.purchasesReference, s.reference)),
      PurchaseCategoryDetail(workspaceId: workspaceId, detail: detail, canCapture: _editable(detail)),
      if (s.withdrawal == null && detail.dueOn != null && !(isBill && billStateOf(s, detail.obligations).kind == BillStateKind.toPay))
        Text(
          l10n.purchasesDueOn(
            appFormatOf(context).dates(DateShape.date).format(detail.dueOn!),
          ),
        ),
    ];
  }

  /// What [detail] charges line by line, and its total.
  List<Widget> _lines(BuildContext context, PurchaseDetail detail, {required bool chargesVat}) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final money = appFormatOf(context).moneyIn(detail.summary.currency);
    return [
      Text(l10n.purchasesLines, style: theme.textTheme.titleSmall),
      for (final line in detail.lines)
        ListTile(
          key: ValueKey('purchase-line-${line.lineNo}'),
          contentPadding: EdgeInsets.zero,
          title: Text(line.description),
          subtitle: Text(
            [
              // a business that charges no VAT enters the total alone: no VAT is no news to it
              if (line.taxStated && (chargesVat || line.taxCents != 0))
                l10n.labelWithValue(l10n.purchasesTaxField, money.formatMinor(line.taxCents!))
              else if (chargesVat)
                l10n.purchasesTaxNotStated,
              // #2573 — what it is for and where its cost belongs.
              purchasePurposeLabel(l10n, line.purpose),
              if (line.priceOnly) l10n.supplierCreditNotePriceHint,
              if (line.placeName.isNotEmpty) line.placeName,
            ].join(' · '),
          ),
          trailing: Text(money.formatMinor(line.grossCents)),
        ),
      Text(
        l10n.labelWithValue(l10n.purchasesTotal, money.formatMinor(detail.grossCents)),
        key: const ValueKey('purchase-total'),
      ),
    ];
  }

  /// The received invoice or the expense behind [detail].
  List<Widget> _evidence(BuildContext context, PurchaseDetail detail) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return [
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
    ];
  }

  /// What can be done with [detail] and what belongs to it: payments, credit notes, the order, the bank, a cost that comes
  /// back. Nothing of it on a withdrawn bill and on its withdrawal.
  List<Widget> _steps(PurchaseDetail detail, VoidCallback? onCredit) {
    final s = detail.summary;
    if (s.withdrawal != null) return const [];
    return [
      if (s.kind == PurchaseKind.bill)
        for (final o in detail.obligations)
          PurchaseClaimSteps(workspaceId: workspaceId, claim: o, canPay: canPay, canRelease: canDecide, onCredit: onCredit),
      SupplierCreditNoteApplied(workspaceId: workspaceId, detail: detail, canDecide: canDecide),
      SupplierCreditNoteLinks(workspaceId: workspaceId, detail: detail, canDecide: canDecide),
      PurchaseLineMatchSection(workspaceId: workspaceId, bill: s, canCapture: canCapture, canDecide: canDecide), // #4964
      PurchaseBankLinesSection(workspaceId: workspaceId, purchaseId: purchaseId), // #5201
      PurchaseRecurringOffer(workspaceId: workspaceId, detail: detail), // #5203 -- this comes back every month
    ];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final detail = approval?.detail ?? shownPurchaseDetail(ref, workspaceId, purchaseId);
    if (detail == null) {
      return _DetailBody(
        title: titled ? l10n.purchasesTitle : null,
        children: const [LoadingView()],
      );
    }
    final s = detail.summary;
    final isBill = s.kind == PurchaseKind.bill;
    final claims = _claimsBelow(detail);
    final onCredit = _creditOf(context, detail);
    return _DetailBody(
      title: titled ? purchaseTitle(l10n, detail) : null,
      children: [
        const SizedBox(height: AppSpacing.sm),
        PurchaseNotice(notice),
        if (isBill || s.withdraws) PurchaseBillStateLine(workspaceId: workspaceId, detail: detail),
        PurchaseWithdrawalLinks(workspaceId: workspaceId, detail: detail, canDecide: canDecide),
        if (s.withdrawal == null) PurchaseStatusChips(workspaceId: workspaceId, detail: detail),
        // a credit note is applied to its bill, never sent for approval: its own section says who can
        if (isBill && s.state == PurchaseState.draft) Text(l10n.purchasesDraftNote),
        if (s.legacy) Text(l10n.purchasesLegacyTag),
        if (approval case final scoped?) ...[
          const PurchaseApprovalEvidenceNote(), // #5002
          ApprovalExchangeRateTile(fx: scoped.fx),
        ],
        PurchaseNewAccount(workspaceId: workspaceId, purchaseId: purchaseId),
        PurchaseDecisionSection(workspaceId: workspaceId, detail: detail, canCapture: canCapture, canDecide: canDecide, closeOnDecision: approval != null),
        ..._steps(detail, onCredit),
        // #4173 — the goods put away against this bill's order, each opening its movement.
        if (_hasGoods(ref, detail))
          ?ref.watch(purchaseOrderStockSeamProvider)?.goodsOfDocument(context, ref, workspaceId: workspaceId, kind: 'bill', id: purchaseId),
        const SizedBox(height: AppSpacing.sm),
        ..._facts(context, detail),
        const SizedBox(height: AppSpacing.lg),
        ..._lines(context, detail, chargesVat: ref.watch(businessChargesVatProvider)),
        // Another currency than the space's: the rate the books read it at.
        if (approval == null)
          PurchaseExchangeRateTile(
            workspaceId: workspaceId,
            summary: s,
            canEdit: s.withdrawal == null && (canCapture || canDecide),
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
        if (_editable(detail) &&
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
        ..._evidence(context, detail),
      ],
    );
  }
}
