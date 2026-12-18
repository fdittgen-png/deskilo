// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — what arrived of an order, on its card: each line received so far
// against what was ordered, and, for a buyer, "record a delivery" on a sent
// or partly received order — the day it arrived (today by default, never
// later), how much of each line (what is left by default) and a note. The
// server records it and moves the order (0684). #4968: a line also rejects
// goods with a reason; they are not received, put away or charged. #5226: every quantity says its unit.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/purchase_order_commands.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import '../../providers/purchase_order_providers.dart';
import '../purchase_order_stock_seam.dart';
import '../standalone/line_unit_text.dart';
import 'purchase_labels.dart';

/// #5226 -- a quantity of a line with the line's unit ("6 kg"); a line stored without a unit shows the number alone.
String _inUnit(AppLocalizations l10n, String shown, String unit) =>
    unit.isEmpty ? shown : l10n.purchaseOrderQuantityInUnit(shown, lineUnitName(l10n, code: unit));

/// #4963 -- what a field that is not a quantity reads as: below zero, so the line is refused as too many.
final ExactQuantity _notAQuantity = -ExactQuantity.parse('1');

class PurchaseOrderReceiptActions extends ConsumerWidget {
  const PurchaseOrderReceiptActions({
    required this.order,
    required this.workspaceId,
    required this.canWrite,
    super.key,
  });

  final PurchaseOrder order;
  final String workspaceId;
  final bool canWrite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final shown =
        order.state != PurchaseOrderState.draft &&
        order.state != PurchaseOrderState.cancelled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (shown || order.lines.any((l) => l.receivedQuantity > ExactQuantity.zero))
          for (final l in order.lines)
            Text(
              [
                l10n.purchaseOrderLineReceived(
                  l.description,
                  _inUnit(l10n, format.quantity(l.receivedQuantity), l.unit),
                  _inUnit(l10n, format.quantity(l.ordered), l.unit),
                ),
                if (l.rejectedQuantity > ExactQuantity.zero) l10n.purchaseOrderLineRejected(_inUnit(l10n, format.quantity(l.rejectedQuantity), l.unit)),
              ].join(' · '),
              key: ValueKey(
                'purchase-order-received-${order.reference}-${l.lineNo}',
              ),
            ),
        // #4171 -- what of each delivery is put away into stock, if asked for.
        if (canWrite)
          ?ref.watch(purchaseOrderStockSeamProvider)?.deliveryActions(
            context,
            ref,
            workspaceId: workspaceId,
            order: order,
          ),
        // #4173 -- the goods put away against this order, each opening its movement.
        if (shown)
          ?ref.watch(purchaseOrderStockSeamProvider)?.goodsOfDocument(
            context,
            ref,
            workspaceId: workspaceId,
            kind: 'order',
            id: order.id,
          ),
        if (canWrite && order.receivable)
          OutlinedButton.icon(
            key: ValueKey('purchase-order-receive-${order.reference}'),
            onPressed: () =>
                _ReceiptSheet(context, ref).open(workspaceId, order),
            icon: const Icon(Icons.inventory_2_outlined),
            label: Text(l10n.purchaseOrderReceive),
          ),
      ],
    );
  }
}

/// The delivery recorded together with its put-away into stock (#4171): both,
/// or neither; the lists are read again once it is done.
extension on _ReceiptSheet {
  /// Records the delivery: with its put-away into stock when the form asks for
  /// it (both, or neither), else as before. Null when done, else the problem.
  Future<String?> _submit(
    ReceiptPutAway? put,
    AppLocalizations l10n,
    String workspaceId,
    PurchaseOrder order,
    PurchaseOrderReceiptDraft d,
    String requestId,
  ) async {
    if (put != null && put.also) {
      return _recordWithPutAway(put, l10n, workspaceId, order, d, requestId);
    }
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'purchase order receipt failed',
      errorText: l10n.purchaseOrderRefused,
      action: () async {
        await scope
            .read(purchaseOrderCommandsProvider)
            .recordReceipt(workspaceId, requestId, d);
      },
    );
    return ok ? null : l10n.purchaseOrderRefused;
  }

  Future<String?> _recordWithPutAway(
    ReceiptPutAway put,
    AppLocalizations l10n,
    String workspaceId,
    PurchaseOrder order,
    PurchaseOrderReceiptDraft d,
    String requestId,
  ) async {
    final problem = await put.record(
      l10n,
      workspaceId,
      order,
      ReceiptDelivery(
        receivedOn: d.receivedOn,
        delivered: d.quantities,
        rejected: d.rejected,
        note: d.note,
        requestId: requestId,
      ),
    );
    if (problem == null) {
      scope
        ..invalidate(purchaseOrdersProvider(workspaceId))
        ..invalidate(purchaseOrderReceiptsProvider(workspaceId));
    }
    return problem;
  }
}

/// The "record a delivery" sheet of one order.
class _ReceiptSheet {
  _ReceiptSheet(this.context, this.ref) : scope = ProviderScope.containerOf(context, listen: false);

  final BuildContext context;
  final WidgetRef ref;

  /// #4910 -- what the open sheet reads and saves through: the app's providers, not the page under it, which may be
  /// built again while the sheet is open.
  final ProviderContainer scope;

  Future<void> open(String workspaceId, PurchaseOrder order) async {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final today = ref.read(clockProvider).now();
    var day = DateTime(today.year, today.month, today.day);
    DateRead dayRead = (date: day, problem: null);
    final fields = FormControllers({
      for (final l in order.lines)
        // #4963: what is left, exactly, in the member's format; read back by the same exact seam
        if (l.remaining > ExactQuantity.zero) 'line-${l.lineNo}': format.quantity(l.remaining, grouped: false),
    });
    final requestId = newRequestId();
    // #4171 -- "also put away" into stock: read first, so the form opens with
    // the places, variants and tracking.
    final put = await ref
        .read(purchaseOrderStockSeamProvider)
        ?.receiptPutAway(context, ref, workspaceId: workspaceId, order: order);
    if (!context.mounted) return;
    // an empty field brings nothing; one that is no exact quantity (not a number, more than six decimals) is refused
    // as too many. A comma or a point is the decimal mark, whatever the locale.
    ExactQuantity read(String key) => fields.text(key).trim().isEmpty
        ? ExactQuantity.zero
        : exactQuantityFromInput(fields.text(key), grouping: false).value ?? _notAQuantity;
    PurchaseOrderReceiptDraft draft() => PurchaseOrderReceiptDraft(
      order: order,
      receivedOn: day,
      note: fields.text('note'),
      quantities: {for (final l in order.lines) l.lineNo: read('line-${l.lineNo}')},
      rejected: _rejections(order, fields, read),
    );
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: l10n.purchaseOrderReceiveTitle(purchaseOrderNumberText(l10n, order)),
        submitLabel: l10n.purchaseOrderReceive,
        submitKey: const ValueKey('purchase-order-receive-confirm'),
        onDispose: () {
          fields.dispose();
          put?.dispose();
        },
        validate: () {
          // The day cannot be later than today: the picker ends there.
          final problems = draft().problemsOn(scope.read(clockProvider).now());
          final dayProblem = dayRead.problem;
          return {
            if (dayProblem != null)
              'day': dateInputProblemText(l10n, dayProblem)
            else if (dayRead.date == null)
              'day': l10n.dateFieldRequired,
            ...?put?.validate(l10n, draft().quantities),
            ..._lineErrors(l10n, draft(), problems),
          };
        },
        onSubmit: () => _submit(put, l10n, workspaceId, order, draft(), requestId),
        builder: (context, refresh) => [
          AppDateField(
            key: const ValueKey('purchase-order-receive-day'),
            fieldKey: 'day',
            label: l10n.purchaseOrderReceivedOn,
            value: dayRead.date,
            first: DateTime(2000),
            last: today,
            pickerHelpText: l10n.purchaseOrderReceivedOn,
            isRequired: true,
            onChanged: (read) {
              dayRead = read;
              if (read.date case final date?) day = date;
            },
          ),
          for (final l in order.lines) ...[
            AppTextField(
              key: ValueKey('purchase-order-receive-line-${l.lineNo}'),
              controller: fields['line-${l.lineNo}'],
              fieldKey: 'line-${l.lineNo}',
              label: l10n.purchaseOrderReceiveLine(
                l.description,
                _inUnit(l10n, format.quantity(l.remaining), l.unit),
              ),
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            if (l.remaining > ExactQuantity.zero) ..._rejectionFields(l10n, fields, l),
          ],
          AppTextField(
            key: const ValueKey('purchase-order-receive-note'),
            controller: fields['note'],
            fieldKey: 'note',
            label: l10n.purchaseOrderReceiveNote,
            maxLength: TextLimits.goodsReceiptNote,
          ),
          if (put != null) ...put.buildAlso(context, refresh),
        ],
      ),
    );
  }
}

/// #4968 -- what each line rejects, as the form holds it: a line with a rejected quantity, with its reason.
Map<int, ReceiptRejection> _rejections(
  PurchaseOrder order,
  FormControllers fields,
  ExactQuantity Function(String key) read,
) => {
  for (final l in order.lines)
    if (!read('rejected-${l.lineNo}').isZero)
      l.lineNo: ReceiptRejection(quantity: read('rejected-${l.lineNo}'), reason: fields.text('reason-${l.lineNo}')),
};

/// The form's words for the lines' problems: too many on each line, nothing on the first, a missing reason on the
/// line that rejects without one.
Map<String, String> _lineErrors(
  AppLocalizations l10n,
  PurchaseOrderReceiptDraft d,
  List<PurchaseOrderReceiptProblem> problems,
) => {
  if (problems.contains(PurchaseOrderReceiptProblem.tooMany))
    for (final l in d.order.lines) 'line-${l.lineNo}': l10n.purchaseOrderReceiveTooMany
  else if (problems.contains(PurchaseOrderReceiptProblem.nothing))
    'line-${d.order.lines.first.lineNo}': l10n.purchaseOrderReceiveNothing,
  if (problems.contains(PurchaseOrderReceiptProblem.rejectionReason))
    for (final e in d.rejected.entries)
      if (e.value.quantity > ExactQuantity.zero && e.value.reason.trim().isEmpty)
        'reason-${e.key}': l10n.purchaseOrderReceiveRejectionReasonNeeded,
};

/// #4968 -- what of the line is refused at the door, and why.
List<Widget> _rejectionFields(AppLocalizations l10n, FormControllers fields, PurchaseOrderLine l) => [
  AppTextField(
    key: ValueKey('purchase-order-receive-rejected-${l.lineNo}'),
    controller: fields['rejected-${l.lineNo}'],
    fieldKey: 'rejected-${l.lineNo}',
    label: l.unit.isEmpty ? l10n.purchaseOrderReceiveRejected(l.description) : l10n.purchaseOrderReceiveRejectedIn(l.description, lineUnitName(l10n, code: l.unit)),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
  ),
  AppTextField(
    key: ValueKey('purchase-order-receive-reason-${l.lineNo}'),
    controller: fields['reason-${l.lineNo}'],
    fieldKey: 'reason-${l.lineNo}',
    label: l10n.purchaseOrderReceiveRejectionReason,
    maxLength: TextLimits.goodsReceiptRejectionReason,
  ),
];
