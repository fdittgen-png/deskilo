// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/kit/bar_title.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/business_link.dart';
import '../../domain/purchase.dart';
import '../../providers/purchase_approval_provider.dart';
import '../../providers/purchase_providers.dart';
import 'linked_business_write.dart';
import 'purchase_detail_view.dart';
import 'purchase_dialogs.dart';
import 'purchase_document_list.dart';
import 'purchase_labels.dart';
import 'purchase_payables.dart';
import 'purchase_receipt_sheet.dart';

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
          PurchasePayablesView(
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
  // As high as the window: the list below, with a title and a close button of its own, is covered.
  builder: (sheet) => Container(
    height: double.infinity,
    padding: EdgeInsets.only(top: MediaQueryData.fromView(View.of(sheet)).viewPadding.top),
    child: PurchaseDetailView(
      workspaceId: workspaceId,
      purchaseId: purchaseId,
      canPay: view.canPay,
      canCapture: view.canCapture,
      canDecide: view.canDecide,
    ),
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
  builder: (_) => PurchaseDetailView(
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
    final detail = shownPurchaseDetail(ref, workspaceId, purchaseId);
    final title = detail == null
        ? const BarTitle.loading()
        : BarTitle(purchaseTitle(context.l10n, detail), whenCut: purchaseNumberTitle(context.l10n, detail.summary));
    final more = [
      if (detail?.summary case PurchaseSummary(:final supplierId?) && final summary)
        ...linkedWriteEntries(context, ref, (
          workspaceId: workspaceId,
          kind: NewLinkedRecordKind.supplier,
          recordId: supplierId,
        ), purchaseNumberTitle(context.l10n, summary)),
    ];
    final actions = [if (more.isNotEmpty) PageMoreMenu(key: const ValueKey('purchase-more'), entries: more)];
    return Scaffold(
      appBar: switch (onClose) {
        final close? => titledRecordPaneBar(
          context,
          title: title,
          onClose: close,
          closeKey: const ValueKey('purchase-close'),
          actions: actions,
        ),
        null => titledPageBar(context, title: title, actions: actions),
      },
      body: PurchaseDetailView(
        workspaceId: workspaceId,
        purchaseId: purchaseId,
        canPay: held.contains(purchasePayPermission),
        canCapture: held.contains(purchaseManagePermission),
        canDecide: held.contains(purchaseDecidePermission),
        titled: false,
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
    // read again, the page stays: the reason for a rejection may be typed over it, and its section asks before it decides;
    // #4414 kept: only the progress is shown here, the failure below
    if (result.isLoading && (!result.hasValue || result.hasError)) {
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
    return PurchaseDetailView(
      workspaceId: workspaceId,
      purchaseId: purchaseId,
      canPay: false,
      canCapture: false,
      canDecide: true,
      approval: result.requireValue,
    );
  }
}
