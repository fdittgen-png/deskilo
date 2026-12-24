// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_approval_reads.dart';
import '../../providers/purchase_approval_provider.dart';
import '../../providers/purchase_providers.dart';
import '../purchase_order_stock_seam.dart';
import 'purchase_approval_evidence.dart';
import 'purchase_bank_lines_section.dart';
import 'purchase_category_detail.dart';
import 'purchase_claims.dart';
import 'purchase_decision_section.dart';
import 'purchase_dialogs.dart';
import 'purchase_document_list.dart';
import 'purchase_exchange_rate.dart';
import 'purchase_labels.dart';
import 'purchase_line_match_section.dart';
import 'purchase_link_inbox.dart';
import 'purchase_payables.dart';
import 'purchase_receipt_sheet.dart';
import 'purchase_recurring_offer.dart';
import 'purchase_status_chips.dart';
import 'supplier_credit_note_links.dart';
import 'supplier_credit_note_opener.dart';
import 'supplier_payables_view.dart';

/// Opens the purchase documents of [workspaceId]. The caller decides when to
/// offer it; the server shows a member their own documents and a manager all.
Future<void> showPurchasesSheet(
  BuildContext context,
  String workspaceId, {
  required bool canCapture,
  bool canPay = false,
  bool canDecide = false,
  bool canOffset = false,
  bool toPay = false,
}) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => PurchasesView(
    workspaceId: workspaceId,
    canCapture: canCapture,
    canPay: canPay,
    canDecide: canDecide,
    canOffset: canOffset,
    toPay: toPay,
  ),
);

/// The list of documents, with the supplier-bill door for who may capture.
@visibleForTesting
class PurchasesView extends ConsumerStatefulWidget {
  const PurchasesView({
    required this.workspaceId,
    required this.canCapture,
    this.canPay = false,
    this.canDecide = false,
    this.canOffset = false,
    this.toPay = false,
    this.supplierId,
    super.key,
  });

  /// #2577 — opened on what is still to pay (the Cash page).
  final bool toPay;

  /// Restricts the existing payable list at the server to this supplier.
  final String? supplierId;

  final String workspaceId;

  /// Whether the signed-in person holds recordOutgoingPayments.
  final bool canPay;

  /// Whether the signed-in person holds approveExpenses.
  final bool canDecide;

  /// Whether the signed-in person may also settle invoices (issueInvoices).
  final bool canOffset;

  /// Whether the signed-in person holds managePurchases; the server decides
  /// again on every write.
  final bool canCapture;

  @override
  ConsumerState<PurchasesView> createState() => _PurchasesViewState();
}

class _PurchasesViewState extends ConsumerState<PurchasesView> {
  late var _toPay = widget.toPay || widget.supplierId != null;

  String get workspaceId => widget.workspaceId;

  Future<void> _add(BuildContext context) async {
    final saved = await showPurchaseBillDialog(context, workspaceId);
    if (saved != true || !context.mounted) return;
    ref.invalidate(purchasesProvider(workspaceId));
    AppSnack.success(context, context.l10n.purchasesSaved);
  }

  Future<void> _addReceipt(BuildContext context) async {
    final submitted = await showPurchaseReceiptSheet(context, workspaceId);
    if (!submitted || !context.mounted) return;
    ref.invalidate(purchasesProvider(workspaceId));
    AppSnack.success(context, context.l10n.purchaseReceiptSubmitted);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final read = widget.supplierId == null ? ref.watch(purchasesProvider(workspaceId)) : null;
    final purchases = read?.value ?? const <PurchaseSummary>[]; // empty-ok: drawn only once the read answered
    final standIn = read == null ? null : ReadsAnswer.of([read]).standIn(onRetry: () => ref.invalidate(purchasesProvider(workspaceId))); // #4097 — failed, refused or loading: said, never "none yet"
    return SheetShell(
      title: l10n.purchasesTitle,
      children: [
        const SizedBox(height: AppSpacing.sm),
        if (widget.supplierId == null)
          SegmentedButton<bool>(
            key: const ValueKey('purchases-tabs'),
            segments: [
              ButtonSegment(
                value: false,
                label: Text(l10n.purchasesTabDocuments),
              ),
              ButtonSegment(value: true, label: Text(l10n.cashHubToPay)),
            ],
            selected: {_toPay},
            onSelectionChanged: (s) => setState(() => _toPay = s.first),
          ),
        const SizedBox(height: AppSpacing.sm),
        if (widget.supplierId case final supplierId?)
          SupplierPayablesView(
            workspaceId: workspaceId,
            supplierId: supplierId,
            canPay: widget.canPay,
            canOffset: widget.canOffset,
            onOpen: (id) => _showDetailSheet(context, workspaceId, id, widget),
          )
        else if (_toPay)
          PurchasePayablesView(
            workspaceId: workspaceId,
            canPay: widget.canPay,
            canOffset: widget.canOffset,
            onOpen: (id) => _showDetailSheet(context, workspaceId, id, widget),
          )
        else ...[
          Text(
            l10n.purchasesIntro,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (widget.canCapture) ...[
            const SizedBox(height: AppSpacing.sm),
            FilledButton.icon(
              key: const ValueKey('purchase-add-bill'),
              onPressed: () => _add(context),
              icon: const Icon(Icons.add),
              label: Text(l10n.purchasesAddBill),
            ),
          ],
          // #2573 — anyone who paid: a receipt of several rates or classes.
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            key: const ValueKey('purchase-add-receipt'),
            onPressed: () => _addReceipt(context),
            icon: const Icon(Icons.receipt_outlined),
            label: Text(l10n.purchaseReceiptAdd),
          ),
          const SizedBox(height: AppSpacing.lg),
          if (standIn != null)
            standIn
          else
            PurchaseDocumentList(
              workspaceId: workspaceId,
              purchases: purchases,
              onOpen: (id) => _showDetailSheet(context, workspaceId, id, widget),
            ),
        ],
      ],
    );
  }
}

/// Opens one document with its lines and evidence.
Future<void> _showDetailSheet(
  BuildContext context,
  String workspaceId,
  String purchaseId,
  PurchasesView view,
) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _PurchaseDetailView(
    workspaceId: workspaceId,
    purchaseId: purchaseId,
    canPay: view.canPay,
    canCapture: view.canCapture,
    canDecide: view.canDecide,
  ),
);

/// #2573 — one document, read only, opened from elsewhere (the decision on
/// the expense request it was filed from): paying, capturing and deciding
/// stay on the purchases page. [canDecide] offers the decision as well, on a credit note; [notice] stands above the document.
Future<void> showPurchaseDetail(
  BuildContext context,
  String workspaceId,
  String purchaseId, {
  bool canDecide = false,
  String? notice,
}) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _PurchaseDetailView(
    workspaceId: workspaceId,
    purchaseId: purchaseId,
    canPay: false,
    canCapture: false,
    canDecide: canDecide,
    notice: notice,
  ),
);

/// #3615 — one document at its address, `/money/purchases/doc/<id>`:
/// beside the purchases table on a large window, a page otherwise. Paying,
/// capturing and deciding follow the person's permissions; the server
/// decides again on every write.
class PurchaseRecord extends ConsumerWidget {
  const PurchaseRecord({
    super.key,
    required this.workspaceId,
    required this.purchaseId,
    required this.held,
    this.onClose,
  });

  final String workspaceId;
  final String purchaseId;

  /// The wire names of the permissions the person holds.
  final Set<String> held;

  /// Set when the document stands beside the table: its close button.
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: switch (onClose) {
        final close? => recordPaneBar(context, title: context.l10n.purchasesTitle, onClose: close, closeKey: const ValueKey('purchase-close')),
        null => pageBar(context, title: context.l10n.purchasesTitle),
      },
      body: _PurchaseDetailView(
        workspaceId: workspaceId,
        purchaseId: purchaseId,
        canPay: held.contains(purchasePayPermission),
        canCapture: held.contains(purchaseManagePermission),
        canDecide: held.contains(purchaseDecidePermission),
      ),
    );
  }
}

/// #3070 — one document opened from the approvals queue: the decision bar is
/// offered, paying and capturing stay on the purchases page; the server
/// decides again on every write.
Future<void> showPurchaseForDecision(
  BuildContext context,
  String workspaceId,
  String purchaseId,
) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _ApprovalPurchaseDetailView(
    workspaceId: workspaceId,
    purchaseId: purchaseId,
  ),
);

class _ApprovalPurchaseDetailView extends ConsumerWidget {
  const _ApprovalPurchaseDetailView({
    required this.workspaceId,
    required this.purchaseId,
  });
  final String workspaceId;
  final String purchaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = (workspaceId: workspaceId, purchaseId: purchaseId);
    final result = ref.watch(purchaseApprovalDetailProvider(key));
    if (result.isLoading) {
      return SheetShell(
        title: context.l10n.purchasesTitle,
        children: const [LoadingView()],
      );
    }
    // #4414 kept: the sheet's shell around the shared read failure below
    if (result.hasError) {
      return SheetShell(
        title: context.l10n.purchasesTitle,
        children: [
          ReadFailureBanner(
            error: result.error!,
            retryKey: const ValueKey('approval-detail-retry'),
            onRetry: () =>
                ref.invalidate(purchaseApprovalDetailProvider(key)),
          ),
        ],
      );
    }
    return _PurchaseDetailView(
      workspaceId: workspaceId,
      purchaseId: purchaseId,
      canPay: false,
      canCapture: false,
      canDecide: true,
      approval: result.requireValue,
    );
  }
}

/// One purchase document as the server read it.
class _PurchaseDetailView extends ConsumerWidget {
  const _PurchaseDetailView({
    required this.workspaceId,
    required this.purchaseId,
    required this.canPay,
    required this.canCapture,
    required this.canDecide,
    this.approval,
    this.notice,
  });

  final String workspaceId;
  final String purchaseId;
  final bool canPay;
  final bool canCapture;
  final bool canDecide;
  final PurchaseApprovalDetail? approval;

  /// Why the step before this page was refused, in words.
  final String? notice;

  /// Records the credit note of the bill [detail]; the server names a rule only to who may record one.
  VoidCallback? _creditOf(BuildContext context, PurchaseDetail detail) => canCapture && detail.creditNoteRule != null
      ? () => recordSupplierCreditNote(context, workspaceId, billId: purchaseId)
      : null;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final detail = approval?.detail ??
        ref.watch(purchaseDetailProvider((workspaceId: workspaceId, purchaseId: purchaseId))).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value;
    if (detail == null) {
      return SheetShell(
        title: l10n.purchasesTitle,
        children: const [LoadingView()],
      );
    }
    final s = detail.summary;
    final money = appFormatOf(context).moneyIn(s.currency);
    final supplier = detail.supplierName == null
        ? l10n.purchasesNoSupplier
        : '${detail.supplierNumber} · ${detail.supplierName}';
    return SheetShell(
      title: purchaseKindLabel(l10n, s.kind),
      children: [
        const SizedBox(height: AppSpacing.sm),
        PurchaseNotice(notice),
        // #2577 — approval, settlement and qualification, apart.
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
        SupplierCreditNoteLinks(workspaceId: workspaceId, detail: detail, canDecide: canDecide),
        PurchaseLineMatchSection(workspaceId: workspaceId, bill: s, canCapture: canCapture, canDecide: canDecide), // #4964
        PurchaseBankLinesSection(workspaceId: workspaceId, purchaseId: purchaseId), // #5201
        PurchaseRecurringOffer(workspaceId: workspaceId, detail: detail), // #5203 -- this comes back every month
        // #4173 — the goods put away against this bill's order, each opening its movement.
        ?ref.watch(purchaseOrderStockSeamProvider)?.goodsOfDocument(context, ref, workspaceId: workspaceId, kind: 'bill', id: purchaseId),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.labelWithValue(l10n.purchasesSupplier, supplier)),
        if (s.reference.isNotEmpty)
          Text(l10n.labelWithValue(l10n.purchasesReference, s.reference)),
        PurchaseCategoryDetail(workspaceId: workspaceId, detail: detail, canCapture: canCapture),
        if (detail.dueOn != null)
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
        if (detail.obligations.isNotEmpty)
          PurchaseClaimsSection(
            workspaceId: workspaceId,
            claims: detail.obligations,
            canPay: canPay,
            canRelease: canDecide,
            onCredit: _creditOf(context, detail),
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
