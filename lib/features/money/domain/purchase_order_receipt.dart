// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — what arrived of a purchase order: one delivery, on its day, with
// how much of each line it brought. The server records it, keeps every
// line within what was ordered and moves the order to partly received or
// received (`record_purchase_order_receipt_v1`, 0684); this layer reads the
// deliveries and checks one before it is recorded. #4968 (1152): a line also
// rejects goods with a reason; they are never received, put away or charged,
// and accepted plus rejected stays within what is left of the line.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'purchase_match.dart';
import 'purchase_order.dart';

/// One delivery of an order.
class PurchaseOrderReceipt {
  const PurchaseOrderReceipt({
    required this.id,
    required this.orderId,
    required this.receivedOn,
    required this.lines,
    this.lineIds = const {},
    this.rejected = const {},
    this.note = '',
  });

  factory PurchaseOrderReceipt.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase order receipt');
    final rows = r.objects(
      'purchase_order_receipt_lines',
      (l) => (
        id: l.stringOr('id'),
        no: l.objectOrNull('purchase_order_lines')?.integer('line_no') ?? 0,
        qty: l.doubleOrNull('quantity') ?? 0,
        rejected: l.doubleOrNull('rejected_quantity') ?? 0,
        reason: l.stringOr('rejection_reason'),
      ),
    );
    return PurchaseOrderReceipt(
      id: r.string('id'),
      orderId: r.string('order_id'),
      receivedOn: r.dateTime('received_on'),
      note: r.stringOr('note'),
      lines: {for (final l in rows) l.no: l.qty},
      lineIds: {for (final l in rows) l.no: l.id},
      rejected: {
        for (final l in rows)
          if (l.rejected > 0) l.no: ReceiptRejection(quantity: l.rejected, reason: l.reason),
      },
    );
  }

  final String id;
  final String orderId;
  final DateTime receivedOn;
  final String note;

  /// How much of each order line (by its number) arrived.
  final Map<int, double> lines;

  /// The stable id of each receipt line (by the order line's number): what a
  /// put-away names (#4171).
  final Map<int, String> lineIds;

  /// What each line (by its number) rejected, with why (#4968).
  final Map<int, ReceiptRejection> rejected;
}

/// #4968 -- goods of one line refused at the door: how many, and why.
class ReceiptRejection {
  const ReceiptRejection({required this.quantity, required this.reason});

  final double quantity;
  final String reason;

  @override
  bool operator ==(Object other) =>
      other is ReceiptRejection && other.quantity == quantity && other.reason == reason;

  @override
  int get hashCode => Object.hash(quantity, reason);
}

/// #4968 -- the lines the server records: `[{line_no, quantity, rejected_quantity?, rejection_reason?}]`, one per line
/// that accepts or rejects something.
List<Map<String, Object>> receiptWireLines(
  Map<int, double> accepted,
  Map<int, ReceiptRejection> rejected,
) => [
  for (final no in {...accepted.keys, ...rejected.keys})
    if ((accepted[no] ?? 0) > 0 || (rejected[no]?.quantity ?? 0) > 0)
      {
        'line_no': no,
        'quantity': accepted[no] ?? 0,
        if (rejected[no] case final r? when r.quantity > 0) ...{
          'rejected_quantity': r.quantity,
          'rejection_reason': r.reason.trim(),
        },
      },
];

/// What a delivery cannot be.
enum PurchaseOrderReceiptProblem {
  /// The order is a draft, received or cancelled.
  notReceivable,

  /// No line brings anything.
  nothing,

  /// A line would receive more than what is left of it.
  tooMany,

  /// A line rejects goods without saying why (#4968).
  rejectionReason,

  /// The day lies after today.
  future,
}

extension PurchaseOrderReceiving on PurchaseOrder {
  /// A sent or partly received order receives its goods.
  bool get receivable =>
      state == PurchaseOrderState.sent ||
      state == PurchaseOrderState.partlyReceived;
}

extension PurchaseOrderLineRemaining on PurchaseOrderLine {
  /// What is still to arrive of the line: what was rejected is not coming (#4968).
  double get remaining =>
      receiptLineLeft(ordered: quantity, received: receivedQuantity, rejected: rejectedQuantity);

  /// Whether a delivery may accept [accepting] and reject [rejecting] of the line (purchase_match.dart).
  ReceiptLineProblem? problemOf(double accepting, ReceiptRejection? rejecting) => receiptLineProblem(
    ordered: quantity,
    received: receivedQuantity,
    rejected: rejectedQuantity,
    accepting: accepting,
    rejecting: rejecting?.quantity ?? 0,
    reason: rejecting?.reason ?? '',
  );
}

/// A delivery being entered: its day, a note, and how much of each line
/// (by its number) arrived; an empty or zero quantity brings nothing.
class PurchaseOrderReceiptDraft {
  const PurchaseOrderReceiptDraft({
    required this.order,
    required this.receivedOn,
    required this.quantities,
    this.rejected = const {},
    this.note = '',
  });

  final PurchaseOrder order;
  final DateTime receivedOn;

  /// What each line accepted.
  final Map<int, double> quantities;

  /// What each line rejected, with why (#4968).
  final Map<int, ReceiptRejection> rejected;
  final String note;

  Iterable<MapEntry<int, double>> get _brought =>
      quantities.entries.where((e) => e.value > 0);

  /// The problem of each line that accepts or rejects something, by the one rule (purchase_match.dart).
  Set<ReceiptLineProblem> get _lineProblems => {
    for (final l in order.lines)
      if ((quantities[l.lineNo] ?? 0) != 0 || (rejected[l.lineNo]?.quantity ?? 0) != 0)
        ?l.problemOf(quantities[l.lineNo] ?? 0, rejected[l.lineNo]),
  };

  /// What keeps the delivery from being recorded on [today], in the order
  /// the form shows them.
  List<PurchaseOrderReceiptProblem> problemsOn(DateTime today) => [
    if (!order.receivable) PurchaseOrderReceiptProblem.notReceivable,
    if (_brought.isEmpty && !rejected.values.any((r) => r.quantity > 0))
      PurchaseOrderReceiptProblem.nothing,
    if (quantities.values.any((q) => q < 0) ||
        rejected.values.any((r) => r.quantity < 0) ||
        _lineProblems.contains(ReceiptLineProblem.moreThanOrdered))
      PurchaseOrderReceiptProblem.tooMany,
    if (_lineProblems.contains(ReceiptLineProblem.reason))
      PurchaseOrderReceiptProblem.rejectionReason,
    if (isoDay(receivedOn).compareTo(isoDay(today)) > 0)
      PurchaseOrderReceiptProblem.future,
  ];

  /// The lines the server records: `[{line_no, quantity}]`, with what a line rejected and why.
  List<Map<String, Object>> toLines() => receiptWireLines(quantities, rejected);
}
