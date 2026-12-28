// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Record a delivery" of an order. The usual delivery is one press: everything arrived as ordered, today, and the goods
// go into stock. "Something is different" opens the lines: how much of each arrived and how much was rejected, and why.
// What is recorded is accepted, which is arrived less rejected, and rejected; the server moves the order.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/write_may_be_saved.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/purchase_goods_again.dart';
import '../../application/purchase_order_commands.dart';
import '../../domain/counterpart.dart';
import '../../domain/purchase_match.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_receipt.dart';
import '../../providers/business_day_provider.dart';
import '../../providers/counterpart_providers.dart';
import '../purchase_order_stock_seam.dart';
import 'delivery_outcome_check.dart';
import 'purchase_goods_again.dart';
import 'purchase_labels.dart';
import 'purchase_order_receipt_line.dart';

/// What a field that is not a quantity reads as: below zero, so its line is refused.
final ExactQuantity _notAQuantity = -ExactQuantity.parse('1');

/// The delivery being entered: its fields, what they come to, and how it is recorded.
class PurchaseOrderReceiptForm {
  PurchaseOrderReceiptForm._({
    required BuildContext context,
    required this.scope,
    required this.workspaceId,
    required this.order,
    required this.put,
    required ({bool linked, Map<int, ExactQuantity> shipped}) supplier,
  }) : shipped = supplier.shipped,
       linked = supplier.linked,
       l10n = context.l10n,
       format = appFormatOf(context),
       lines = [
         for (final l in order.lines)
           if (l.remaining > ExactQuantity.zero) l,
       ] {
    today = scope.read(businessDayProvider);
    day = (date: today, problem: null);
    fields = FormControllers({
      // what is left, exactly, in the member's format; read back by the same exact seam
      for (final l in lines) 'line-${l.lineNo}': format.quantity(_startOf(l), grouped: false),
    });
    // what the supplier says it shipped is checked line by line
    linesOpen = shipped.isNotEmpty || (put?.opensLines ?? false);
  }

  /// What the field of [l] starts with: what the linked supplier shipped of it, never more than is left; without a
  /// shipment all that is left.
  ExactQuantity _startOf(PurchaseOrderLine l) {
    if (shipped.isEmpty) return l.remaining;
    final sent = shipped[l.lineNo] ?? ExactQuantity.zero;
    return sent > l.remaining ? l.remaining : sent;
  }

  /// What a receipt of [order] starts with where its linked supplier shipped something: read again now, because nothing
  /// tells the open page of a delivery. Empty for an order that is not shared, and where it cannot be read. With it, whether the
  /// supplier shares the order and so says itself which refused goods it sends again.
  static Future<({bool linked, Map<int, ExactQuantity> shipped})> _shippedOf(ProviderContainer scope, String workspaceId, String orderId) async {
    final shared = counterpartsProvider(workspaceId);
    // the page reads the shared orders where the business has them; the form asks for nothing on its own
    if (!scope.exists(shared)) return (linked: false, shipped: const <int, ExactQuantity>{});
    var linked = false;
    try {
      final known = await scope.read(shared.future);
      linked = supplierSaysGoodsAgain(known, orderId);
      if (counterpartOf(known, CounterpartKind.purchaseOrder, orderId) == null) return (linked: linked, shipped: const <int, ExactQuantity>{});
      final rows = await scope.refresh(shared.future);
      return (
        linked: supplierSaysGoodsAgain(rows, orderId),
        shipped: counterpartOf(rows, CounterpartKind.purchaseOrder, orderId)?.shipment?.proposed ?? const <int, ExactQuantity>{},
      );
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'what a linked supplier shipped was not read', error: e, stackTrace: st);
      return (linked: linked, shipped: const <int, ExactQuantity>{}); // the form then opens with what is left, as for any order
    }
  }

  /// Opens the form that records a delivery of [order]. The stock side is read first, so the form opens with the places,
  /// the variants and what each item asks for.
  static Future<void> show(
    BuildContext context,
    WidgetRef ref, {
    required String workspaceId,
    required PurchaseOrder order,
  }) async {
    final scope = ProviderScope.containerOf(context, listen: false);
    final put = await ref
        .read(purchaseOrderStockSeamProvider)
        ?.receiptPutAway(context, ref, workspaceId: workspaceId, order: order);
    final supplier = await _shippedOf(scope, workspaceId, order.id);
    if (!context.mounted) return;
    final form = PurchaseOrderReceiptForm._(
      context: context,
      scope: scope,
      workspaceId: workspaceId,
      order: order,
      put: put,
      supplier: supplier,
    );
    await showAppFormSheet(
      context,
      AppFormSheet(
        title: context.l10n.purchaseOrderReceiveTitle(purchaseOrderNumberText(context.l10n, order)),
        submitLabel: context.l10n.purchaseOrderReceiveSubmit,
        submitKey: const ValueKey('purchase-order-receive-confirm'),
        onDispose: form.dispose,
        validate: form.validate,
        onSubmit: form.submit,
        builder: form.build,
      ),
    );
  }

  /// The app's providers, not the page under the sheet, which may be built again while the sheet is open.
  final ProviderContainer scope;
  final AppLocalizations l10n;
  final AppFormat format;
  final String workspaceId;
  final PurchaseOrder order;

  /// The stock's part of the form; null where nothing is put into stock.
  final ReceiptPutAway? put;

  /// What the linked supplier shipped and nobody received yet, by the number of the line; empty for any other order.
  final Map<int, ExactQuantity> shipped;

  /// Whether the supplier shares the order; it then says whether refused goods are sent again, and the form does not ask.
  bool linked;

  /// The answers given, by the number of the line: whether the supplier sends others for what it rejects.
  final Map<int, bool?> _again = {};

  /// The field of the note.
  static const _note = 'note';

  /// The lines something is still to come of.
  final List<PurchaseOrderLine> lines;

  /// The business's day: no delivery arrived later.
  late final DateTime today;
  late final FormControllers fields;
  late DateRead day;

  /// Whether the lines are shown: from the start where one needs an entry, else once something is different.
  late bool linesOpen;

  /// One per form: a retry of the same delivery answers once.
  final String requestId = newRequestId();

  /// The answer of a delivery without put-away was lost: it may be saved, and the form offers to check.
  bool _mayBeSaved = false;

  /// Whether the delivery was last sent together with its put-away: a repeat of one that may be saved goes the same
  /// way, under the same request id.
  bool _together = false;

  /// Lets go of the fields.
  void dispose() {
    fields.dispose();
    put?.dispose();
  }

  /// The quantity typed at [key]: nothing for an empty field, below zero for one that is no exact quantity. A comma or
  /// a point is the decimal mark, whatever the locale.
  ExactQuantity _read(String key) => fields.text(key).trim().isEmpty
      ? ExactQuantity.zero
      : exactQuantityFromInput(fields.text(key), grouping: false).value ?? _notAQuantity;

  /// What arrived of [l].
  ExactQuantity _arrived(PurchaseOrderLine l) => _read('line-${l.lineNo}');

  /// What of [l] was refused at the door.
  ExactQuantity _rejected(PurchaseOrderLine l) => _read('rejected-${l.lineNo}');

  /// What of [l] is accepted: arrived less rejected; below zero while one of the two cannot be read.
  ExactQuantity _accepted(PurchaseOrderLine l) =>
      _arrived(l).isNegative || _rejected(l).isNegative ? _notAQuantity : _arrived(l) - _rejected(l);

  /// What [l] rejects with its reason; null when nothing is rejected.
  ReceiptRejection? _rejectionOf(PurchaseOrderLine l) =>
      _rejected(l).isZero ? null : ReceiptRejection(
          quantity: _rejected(l),
          reason: fields.text('reason-${l.lineNo}'),
          again: linked ? null : _again[l.lineNo],
        );

  /// The delivery as entered.
  PurchaseOrderReceiptDraft _draft() => PurchaseOrderReceiptDraft(
    order: order,
    receivedOn: day.date ?? today,
    note: fields.text(_note),
    asksAgain: !linked,
    quantities: {for (final l in lines) l.lineNo: _accepted(l)},
    rejected: {for (final l in lines) l.lineNo: ?_rejectionOf(l)},
  );

  /// What keeps the delivery from being recorded, field by field; a problem in a line opens the lines.
  FieldErrors validate() {
    final draft = _draft();
    final dayProblem = day.problem;
    final inLines = {
      if (lines.isNotEmpty &&
          draft.problemsOn(today).contains(PurchaseOrderReceiptProblem.nothing))
        'line-${lines.first.lineNo}': l10n.purchaseOrderReceiveNothing,
      for (final l in lines) ..._lineErrors(l),
      ...?put?.validate(l10n, draft.quantities),
    };
    if (inLines.isNotEmpty) linesOpen = true;
    return {
      if (dayProblem != null)
        'day': dateInputProblemText(l10n, dayProblem)
      else if (day.date == null)
        'day': l10n.dateFieldRequired,
      ...inLines,
    };
  }

  /// The first problem of [l]: more than what is left, more rejected than arrived, or no reason or no answer for
  /// what is rejected.
  FieldErrors _lineErrors(PurchaseOrderLine l) {
    final n = l.lineNo;
    final refused = _rejectionOf(l);
    if (_arrived(l).isNegative || _arrived(l) > l.remaining) return {'line-$n': l10n.purchaseOrderReceiveTooMany};
    if (_accepted(l).isNegative) return {'rejected-$n': l10n.purchaseOrderReceiveRejectedTooMany};
    return {
      if (l.problemOf(_accepted(l), refused) == ReceiptLineProblem.reason)
        'reason-$n': l10n.purchaseOrderReceiveRejectionReasonNeeded,
      if (!linked && refused != null && PurchaseOrderReceiptDraft.lacksAnswer(refused)) 'again-$n': l10n.purchaseGoodsAgainMissing,
    };
  }

  /// Records the delivery: with its put-away when goods of it go into stock (both, or neither), else alone. Null when
  /// done, else what to say.
  Future<String?> submit() async {
    final draft = _draft();
    final put = this.put;
    if (!_mayBeSaved && !(put?.mayBeSaved ?? false)) _together = put?.takes(draft.quantities) ?? false;
    if (put != null && _together) return _recordWithPutAway(put, draft);
    final problem = await guardSave(
      domain: 'money',
      message: 'purchase order receipt failed',
      requestId: requestId,
      action: () async {
        await scope.read(purchaseOrderCommandsProvider).recordReceipt(workspaceId, requestId, draft);
      },
      problem: (e) {
        _mayBeSaved = writeMayBeSaved(e);
        // shared meanwhile: from now on the supplier says it, and the form no longer asks
        final now = PurchaseGoodsAgainRefusal.of(e) == PurchaseGoodsAgainRefusal.linked;
        linked = linked || now;
        if (now) return l10n.purchaseGoodsAgainLinked(order.supplierName);
        return _mayBeSaved ? l10n.stockPutAwayMayBeSaved : l10n.purchaseOrderRefused;
      },
    );
    if (problem == null) put?.readAgain();
    return problem;
  }

  /// Records [draft] and its put-away in one command; the lists are read again once it is done.
  Future<String?> _recordWithPutAway(ReceiptPutAway put, PurchaseOrderReceiptDraft draft) async {
    final problem = await put.record(
      l10n,
      workspaceId,
      order,
      ReceiptDelivery(
        receivedOn: draft.receivedOn,
        delivered: draft.quantities,
        rejected: draft.rejected,
        note: draft.note,
        requestId: requestId,
      ),
    );
    if (problem == null) {
      scope.read(purchaseOrderCommandsProvider).receiptRecorded(workspaceId);
      put.readAgain();
    }
    return problem;
  }

  /// The form: what usually happens, the day, the stock's switch, and the lines once they are open.
  List<Widget> build(BuildContext context, VoidCallback refresh) => [
    if (!linesOpen)
      Text(
        put?.usual(l10n) ?? l10n.purchaseOrderReceiveUsual,
        key: const ValueKey('purchase-order-receive-usual'),
        style: Theme.of(context).textTheme.titleMedium,
      ),
    if (shipped.isNotEmpty)
      Text(
        l10n.purchaseOrderReceiveShipped(order.supplierName),
        key: const ValueKey('purchase-order-receive-shipped'),
      ),
    AppDateField(
      key: const ValueKey('purchase-order-receive-day'),
      fieldKey: 'day',
      label: l10n.purchaseOrderReceivedOn,
      value: day.date,
      first: DateTime(2000),
      last: today,
      pickerHelpText: l10n.purchaseOrderReceivedOn,
      isRequired: true,
      onChanged: (read) => day = read,
    ),
    ...?put?.buildSwitch(context, refresh, linesOpen: linesOpen, locked: _mayBeSaved),
    if (linesOpen)
      ..._openLines(context, refresh)
    else
      Row(
        children: [
          Flexible(
            child: TextButton(
              key: const ValueKey('purchase-order-receive-different'),
              onPressed: () {
                linesOpen = true;
                refresh();
              },
              child: Text(l10n.purchaseOrderReceiveDifferent),
            ),
          ),
          HelpDot(l10n.purchaseOrderReceive, anchor: MoneyHelpAnchor.moneyPurchasesDelivery),
        ],
      ),
    if (_mayBeSaved)
      DeliveryOutcomeCheck(keyName: 'purchase-order-receive-check', workspaceId: workspaceId, order: order),
  ];

  /// Each line with what arrived, what was rejected and what the stock adds, then the note.
  List<Widget> _openLines(BuildContext context, VoidCallback refresh) => [
    for (final l in lines) ...[
      PurchaseOrderReceiptLine(
        line: l,
        fields: fields,
        accepted: () => _accepted(l),
        rejects: () => _rejected(l) > ExactQuantity.zero,
        again: PurchaseGoodsAgainQuestion(
          lineNo: l.lineNo,
          supplier: order.supplierName,
          linked: linked,
          answer: _again[l.lineNo],
          onAnswer: (answer) {
            _again[l.lineNo] = answer;
            refresh();
          },
        ),
      ),
      ...?put?.buildLine(context, l.lineNo, refresh),
      const FormGap(),
    ],
    AppTextField(
      key: const ValueKey('purchase-order-receive-note'),
      controller: fields[_note],
      fieldKey: _note,
      label: l10n.purchaseOrderReceiveNote,
      maxLength: TextLimits.goodsReceiptNote,
    ),
  ];
}
