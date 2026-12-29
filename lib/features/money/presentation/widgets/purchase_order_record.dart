// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3842 — one purchase order: its reference, state, supplier and total, and
// what may be done with it (print, edit and mark sent while a draft, cancel
// while open, the send states of #3774 and the goods receipt). It is the
// record at its address, `/money/purchase-orders/order/<id>`: beside the
// orders table on a large window and a page of its own otherwise, a phone
// included (#4492). The server still decides every write.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/page_more_menu.dart';
import '../../../../core/ui/kit/record_pane_bar.dart';
import '../../../../core/ui/kit/status_chip.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/purchase_order_commands.dart';
import '../../application/receivables.dart' show InvoiceStatusKind;
import '../../domain/business_link.dart';
import '../../domain/counterpart.dart';
import '../../domain/purchase.dart';
import '../../domain/purchase_order.dart';
import '../../domain/seller_address.dart';
import '../../providers/agreed_articles_provider.dart' show agreedArticlesProvider;
import '../../providers/purchase_order_providers.dart';
import '../invoicing/invoicing_words.dart' show statusToneOf;
import '../orders/close_rest_sheet.dart';
import '../orders/counterpart_card.dart';
import '../orders/counterpart_reason_shown.dart';
import '../orders/purchase_order_shipment_part.dart';
import '../other_server/remote_purchase_part.dart';
import '../purchase_order_print.dart';
import '../screens/money_view_data.dart';
import 'linked_business_write.dart';
import 'purchase_labels.dart';
import 'purchase_order_project.dart';
import 'purchase_order_receipt_actions.dart';
import 'purchase_order_send_actions.dart';
import 'purchase_order_sheet.dart';
import 'remember_agreed_articles.dart';

/// The words of an order's [state]; a state this app does not know is
/// shown as the server's [wire] text (#3730).
String _stateLabel(AppLocalizations l10n, AppFormat format, PurchaseOrder order) => switch (order.state) {
  PurchaseOrderState.closed => purchaseRestClosedText(l10n, format, order.receivedCount),
  final state => purchaseOrderStateLabel(l10n, state, wire: order.stateWire),
};

/// The tone of an order's [state]: the invoice's tone for the same meaning
/// (`statusToneOf`), so one meaning has one colour on every money page — a
/// draft and a cancelled order say nothing to act on, an order sent or
/// partly arrived waits for its supplier, an order received, or closed with
/// what came, is done. A
/// state this app does not know claims no meaning.
StatusTone _stateTone(PurchaseOrderState state) => switch (state) {
  PurchaseOrderState.unknown => StatusTone.neutral,
  PurchaseOrderState.draft => statusToneOf(InvoiceStatusKind.draft),
  PurchaseOrderState.sent ||
  PurchaseOrderState.partlyReceived => statusToneOf(
    InvoiceStatusKind.awaitingCustomer,
  ),
  PurchaseOrderState.received || PurchaseOrderState.closed => statusToneOf(InvoiceStatusKind.paid),
  PurchaseOrderState.cancelled => statusToneOf(InvoiceStatusKind.cancelled),
};

/// The state of [order] as the table, the card and the record say it: its
/// words on its tone, the quantities of a closed order in [format].
StatusChip purchaseOrderStateChip(
  AppLocalizations l10n,
  PurchaseOrder order, {
  required AppFormat format,
  Key? key,
}) => StatusChip(
  key: key,
  label: _stateLabel(l10n, format, order),
  tone: _stateTone(order.state),
);

/// The space's name and address, printed at the top of an order.
typedef OrderLetterhead = ({String name, Map<String, Object?> data});

/// The order [orderId] as a record: read from the space's orders, with the
/// writes the person holds. [onClose] is set when it stands beside the
/// table.
class PurchaseOrderRecord extends ConsumerWidget {
  const PurchaseOrderRecord({required this.orderId, this.onClose, super.key});

  final String orderId;
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    final canWrite = MoneyViewData.purchasePermissionNames(ref)
        .contains(purchaseManagePermission);
    final orders = workspace == null
        ? null
        : ref.watch(purchaseOrdersProvider(workspace.id)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final order = orders?.value
        ?.where((o) => o.id == orderId)
        .firstOrNull; // empty-ok: an order not read yet shows the loading view
    final title = switch (order) {
      final o? => purchaseOrderHeading(context.l10n, appFormatOf(context), o),
      null => context.l10n.purchaseOrdersTitle,
    };
    final more = [
      if ((workspace, order) case (final w?, final o?))
        ...linkedWriteEntries(context, ref, (
          workspaceId: w.id,
          kind: NewLinkedRecordKind.supplier,
          recordId: o.supplierId,
        ), title),
    ];
    final actions = [if (more.isNotEmpty) PageMoreMenu(key: const ValueKey('purchase-order-more'), entries: more)];
    return Scaffold(
      appBar: switch (onClose) {
        final close? => recordPaneBar(
          context,
          title: title,
          onClose: close,
          closeKey: const ValueKey('purchase-order-close'),
          actions: actions,
        ),
        null => pageBar(context, title: title, actions: actions),
      },
      body: switch ((workspace, order, orders)) {
        (final w?, final o?, _) => ListView(
          key: ValueKey('purchase-order-panel-${o.reference}'),
          padding: AppSpacing.mdAll,
          children: [
            PurchaseOrderDetails(
              order: o,
              workspaceId: w.id,
              canWrite: canWrite,
              letterhead: (name: w.name, data: sellerLetterhead(w)),
            ),
          ],
        ),
        // A read that failed says so and offers the same read again: it is
        // never drawn as "no orders".
        (final w?, _, AsyncError(:final error)) => Padding(
          padding: AppSpacing.mdAll,
          child: ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('purchase-order-retry'),
            onRetry: () => ref.invalidate(purchaseOrdersProvider(w.id)),
          ),
        ),
        (_, _, AsyncData()) => EmptyState(
          key: const ValueKey('purchase-order-gone'),
          icon: Icons.local_shipping_outlined,
          title: l10n.purchaseOrdersEmpty,
        ),
        _ => const LoadingView(),
      },
    );
  }
}

/// What an order says and what may be done with it.
class PurchaseOrderDetails extends ConsumerWidget {
  const PurchaseOrderDetails({
    required this.order,
    required this.workspaceId,
    required this.canWrite,
    required this.letterhead,
    super.key,
  });

  final PurchaseOrder order;
  final String workspaceId;
  final bool canWrite;
  final OrderLetterhead letterhead;

  /// Who else reads the reason that is typed for the order, where it is shared.
  Widget get _reasonShown =>
      CounterpartReasonShown(workspaceId: workspaceId, kind: CounterpartKind.purchaseOrder, documentId: order.id);

  /// Asks why the order is cancelled and cancels it; a refusal is told in the form.
  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final reason = FormControllers();
    final requestId = newRequestId();
    await showScopedFormSheet(
      context,
      (ref) => AppFormSheet(
        title: l10n.purchaseOrderCancel,
        submitLabel: l10n.purchaseOrderCancel,
        submitKey: const ValueKey('purchase-order-cancel-confirm'),
        onDispose: reason.dispose,
        validate: () => reason.values['reason']!.isEmpty
            ? {'reason': l10n.purchaseOrderCancelReason}
            : const {},
        onSubmit: () async {
          final ok = await runGuarded(
            ref.context,
            domain: 'money',
            message: 'purchase order cancel failed',
            requestId: requestId,
            errorText: l10n.purchaseOrderRefused,
            action: () async {
              await ref
                  .read(purchaseOrderCommandsProvider)
                  .cancel(
                    workspaceId,
                    order,
                    reason.values['reason']!,
                    requestId,
                  );
            },
          );
          return ok ? null : l10n.purchaseOrderRefused;
        },
        builder: (context, refresh) => [
          _reasonShown,
          AppTextField(
            key: const ValueKey('purchase-order-cancel-reason'),
            controller: reason['reason'],
            fieldKey: 'reason',
            label: l10n.purchaseOrderCancelReason,
            maxLength: TextLimits.orderCancelReason,
          ),
        ],
      ),
    );
  }

  /// Asks why the rest is closed and closes it; a refusal is told in the form.
  Future<void> _closeRest(BuildContext context) {
    final l10n = context.l10n;
    return showCloseRestSheet(
      context,
      hint: l10n.orderRestHintPurchase,
      reader: _reasonShown,
      maxLength: TextLimits.orderCancelReason,
      close: (ref, reason, requestId) async {
        String? refusal;
        final closed = await runGuarded(
          ref.context,
          domain: 'money',
          message: 'purchase order rest close failed',
          requestId: requestId,
          errorText: l10n.purchaseOrderRefused,
          action: () async {
            try {
              await ref.read(purchaseOrderCommandsProvider).closeRest(workspaceId, order, reason, requestId);
            } on Object catch (e, st) {
              refusal = purchaseRestRefusal(l10n, e);
              Error.throwWithStackTrace(e, st);
            }
          },
        );
        return closed ? null : refusal ?? l10n.purchaseOrderRefused;
      },
    );
  }

  Future<void> _markSent(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final requestId = newRequestId();
    final sent = await runGuarded(
      context,
      domain: 'money',
      message: 'purchase order mark sent failed',
      requestId: requestId,
      errorText: l10n.purchaseOrderRefused,
      action: () async {
        await ref
            .read(purchaseOrderCommandsProvider)
            .markSent(workspaceId, order, requestId);
      },
    );
    if (!sent || !context.mounted) return;
    final missed = await ref.read(agreedArticlesProvider.notifier).remember(workspaceId, order.id);
    if (context.mounted) tellNotRemembered(context, missed);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final total = appFormatOf(context)
        .moneyIn(order.currency)
        .formatMinor(order.totalCents);
    final draft = order.state == PurchaseOrderState.draft;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                purchaseOrderHeading(l10n, appFormatOf(context), order),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            // A state's words may be long (a state this app does not
            // know is said with its text, #3730): the chip gives way.
            Flexible(
              child: purchaseOrderStateChip(
                l10n,
                order, format: appFormatOf(context),
                key: ValueKey('purchase-order-state-${order.reference}'),
              ),
            ),
          ],
        ),
        Text(l10n.purchaseOrderSummary(order.supplierName, total)),
        Text(
          l10n.labelWithValue(
            l10n.purchaseOrderExpected,
            switch (order.expectedDay) {
              final d? => appFormatOf(context).dates(DateShape.date).format(d),
              null => l10n.purchaseOrderNoDay,
            },
          ),
          key: ValueKey('purchase-order-expected-${order.reference}'),
        ),
        PurchaseOrderSellerDays(order: order),
        if (order.orderedThroughLink)
          Text(l10n.purchaseOrderSentLinked, key: ValueKey('purchase-order-linked-${order.reference}')),
        if (order.note.trim().isNotEmpty)
          Text(
            l10n.labelWithValue(l10n.purchaseOrderNote, order.note.trim()),
            key: ValueKey('purchase-order-note-${order.reference}'),
          ),
        PurchaseOrderProjectLine(order: order, workspaceId: workspaceId),
        if (order.state == PurchaseOrderState.closed)
          Text(l10n.orderRestClosedBecause(order.closeReason), key: ValueKey('purchase-order-closed-${order.reference}')),
        const FormGap.small(),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            OutlinedButton.icon(
              key: ValueKey('purchase-order-print-${order.reference}'),
              onPressed: () => PurchaseOrderPrint(context, ref).show(
                workspaceId: workspaceId,
                order: order,
                letterhead: letterhead,
              ),
              icon: const Icon(Icons.print_outlined),
              label: Text(l10n.purchaseOrderPrint),
            ),
            // the form would save the invented address and note: a filmed order is only read
            if (canWrite && draft && !ref.watch(recordingPrivacyProvider))
              OutlinedButton.icon(
                key: ValueKey('purchase-order-edit-${order.reference}'),
                onPressed: () => PurchaseOrderSheet(
                  context,
                  ref,
                ).open(workspaceId: workspaceId, orderId: order.id),
                icon: const Icon(Icons.edit_outlined),
                label: Text(l10n.purchaseOrderEdit),
              ),
            if (canWrite && draft)
              OutlinedButton.icon(
                key: ValueKey('purchase-order-sent-${order.reference}'),
                onPressed: () => _markSent(context, ref),
                icon: const Icon(Icons.outbox_outlined),
                label: Text(l10n.purchaseOrderMarkSent),
              ),
            if (canWrite && order.restClosable)
              OutlinedButton.icon(
                key: ValueKey('purchase-order-close-rest-${order.reference}'),
                onPressed: () => _closeRest(context),
                icon: const Icon(Icons.task_alt),
                label: Text(l10n.orderRestClose),
              ),
            if (canWrite && order.state.open)
              TextButton(
                key: ValueKey('purchase-order-cancel-${order.reference}'),
                onPressed: () => _cancel(context, ref),
                child: Text(l10n.purchaseOrderCancel),
              ),
          ],
        ),
        RemotePurchasePart(workspaceId: workspaceId, order: order),
        PurchaseOrderSendActions(
          order: order,
          workspaceId: workspaceId,
          canWrite: canWrite,
          letterhead: letterhead,
        ),
        // before the lines: a change that waits for an answer is seen as soon as the order opens
        CounterpartCard(
          workspaceId: workspaceId,
          kind: CounterpartKind.purchaseOrder,
          documentId: order.id,
          partyId: order.supplierId,
          revision: order.state == PurchaseOrderState.sent ? order.revision : null,
          purchase: order,
        ),
        PurchaseOrderOnItsWay(order: order, workspaceId: workspaceId),
        PurchaseOrderReceiptActions(
          order: order,
          workspaceId: workspaceId,
          canWrite: canWrite,
        ),
      ],
    );
  }
}
