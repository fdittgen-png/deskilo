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
        qty: orderQuantityOf(l.raw('quantity')),
        rejected: orderQuantityOf(l.raw('rejected_quantity')),
        reason: l.stringOr('rejection_reason'),
      ),
    );
    // #4963: a line of no order line, or one named twice, is refused, never merged into another
    final named = <int>{};
    for (final l in rows) {
      if (l.no < 1 || !named.add(l.no)) throw FormatException('purchase order receipt: line ${l.no} is unknown or twice');
    }
    return PurchaseOrderReceipt(
      id: r.string('id'),
      orderId: r.string('order_id'),
      receivedOn: r.dateTime('received_on'),
      note: r.stringOr('note'),
      lines: {for (final l in rows) l.no: l.qty},
      lineIds: {for (final l in rows) l.no: l.id},
      rejected: {
        for (final l in rows)
          if (l.rejected > ExactQuantity.zero) l.no: ReceiptRejection(quantity: l.rejected, reason: l.reason),
      },
    );
  }

  final String id;
  final String orderId;
  final DateTime receivedOn;
  final String note;

  /// How much of each order line (by its number) arrived, exactly (#4963).
  final Map<int, ExactQuantity> lines;

  /// The stable id of each receipt line (by the order line's number): what a
  /// put-away names (#4171).
  final Map<int, String> lineIds;

  /// What each line (by its number) rejected, with why (#4968).
  final Map<int, ReceiptRejection> rejected;
}

/// #4968 -- goods of one line refused at the door: how many, and why.
class ReceiptRejection {
  const ReceiptRejection({required this.quantity, required this.reason, this.again});

  final ExactQuantity quantity;
  final String reason;

  /// Whether the supplier sends others for them; null where nobody was asked, which counts as closed.
  final bool? again;

  @override
  bool operator ==(Object other) =>
      other is ReceiptRejection && other.quantity == quantity && other.reason == reason && other.again == again;

  @override
  int get hashCode => Object.hash(quantity, reason, again);
}

/// #4968 -- the lines the server records: `[{line_no, quantity, rejected_quantity?, rejection_reason?, again?}]`, one per line
/// that accepts or rejects something. #4963: each quantity is its exact canonical text, which the server reads as
/// `numeric` digit for digit.
List<Map<String, Object>> _receiptWireLines(
  Map<int, ExactQuantity> accepted,
  Map<int, ReceiptRejection> rejected,
) => [
  for (final no in {...accepted.keys, ...rejected.keys})
    if ((accepted[no] ?? ExactQuantity.zero) > ExactQuantity.zero || (rejected[no]?.quantity ?? ExactQuantity.zero) > ExactQuantity.zero)
      {
        'line_no': no,
        'quantity': (accepted[no] ?? ExactQuantity.zero).text,
        if (rejected[no] case final r? when r.quantity > ExactQuantity.zero) ...{
          'rejected_quantity': r.quantity.text,
          'rejection_reason': r.reason.trim(),
          'again': ?r.again,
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

  /// A line rejects goods, and nobody said whether the supplier sends others.
  again,

  /// A quantity names a line the order does not have (#4963): refused, never dropped.
  unknownLine,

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
  /// What is still to arrive of the line, exactly: what was refused is not coming, unless it is sent again.
  ExactQuantity get remaining =>
      receiptLineLeft(ordered: ordered, received: receivedQuantity, rejected: refusedForGood);

  /// How much of what is still to arrive stands for refused goods that are sent again.
  ExactQuantity get stillComesAgain => replacedQuantity < remaining ? replacedQuantity : remaining;

  /// Whether a delivery may accept [accepting] and reject [rejecting] of the line (purchase_match.dart).
  ReceiptLineProblem? problemOf(ExactQuantity accepting, ReceiptRejection? rejecting) => receiptLineProblem(
    ordered: ordered,
    received: receivedQuantity,
    rejected: refusedForGood,
    accepting: accepting,
    rejecting: rejecting?.quantity,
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
    this.asksAgain = false,
  });

  /// Whether whoever records the delivery says if the supplier sends others for rejected goods; on an order shared with a
  /// linked supplier that one says it.
  final bool asksAgain;
  final PurchaseOrder order;
  final DateTime receivedOn;

  /// What each line accepted, exactly (#4963).
  final Map<int, ExactQuantity> quantities;

  /// What each line rejected, with why (#4968).
  final Map<int, ReceiptRejection> rejected;
  final String note;

  Iterable<MapEntry<int, ExactQuantity>> get _brought =>
      quantities.entries.where((e) => e.value > ExactQuantity.zero);

  /// The problem of each line that accepts or rejects something, by the one rule (purchase_match.dart).
  Set<ReceiptLineProblem> get _lineProblems => {
    for (final l in order.lines)
      if (!(quantities[l.lineNo]?.isZero ?? true) || !(rejected[l.lineNo]?.quantity.isZero ?? true))
        ?l.problemOf(quantities[l.lineNo] ?? ExactQuantity.zero, rejected[l.lineNo]),
  };

  /// A line number that accepts or rejects something and is no line of the order.
  bool get _namesUnknownLine {
    final known = {for (final l in order.lines) l.lineNo};
    return [
      for (final e in quantities.entries)
        if (!e.value.isZero) e.key,
      for (final e in rejected.entries)
        if (!e.value.quantity.isZero) e.key,
    ].any((no) => !known.contains(no));
  }

  /// What keeps the delivery from being recorded on [today], in the order
  /// the form shows them.
  List<PurchaseOrderReceiptProblem> problemsOn(DateTime today) => [
    if (!order.receivable) PurchaseOrderReceiptProblem.notReceivable,
    if (_brought.isEmpty && !rejected.values.any((r) => r.quantity > ExactQuantity.zero))
      PurchaseOrderReceiptProblem.nothing,
    if (_namesUnknownLine) PurchaseOrderReceiptProblem.unknownLine,
    if (quantities.values.any((q) => q.isNegative) ||
        rejected.values.any((r) => r.quantity.isNegative) ||
        _lineProblems.contains(ReceiptLineProblem.moreThanOrdered))
      PurchaseOrderReceiptProblem.tooMany,
    if (_lineProblems.contains(ReceiptLineProblem.reason))
      PurchaseOrderReceiptProblem.rejectionReason,
    if (asksAgain && rejected.values.any(lacksAnswer)) PurchaseOrderReceiptProblem.again,
    if (isoDay(receivedOn).compareTo(isoDay(today)) > 0)
      PurchaseOrderReceiptProblem.future,
  ];

  /// Whether [r] rejects something of which nobody said if others come for it.
  static bool lacksAnswer(ReceiptRejection r) => r.quantity > ExactQuantity.zero && r.again == null;

  /// The lines the server records: `[{line_no, quantity}]`, with what a line rejected and why.
  List<Map<String, Object>> toLines() => _receiptWireLines(quantities, rejected);
}
