// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — the space's purchase orders to its suppliers: a document of its
// own, separate from the bill that arrives later. The server numbers it,
// holds its state and decides who may write it
// (`save_purchase_order_v1`, 0681); this layer reads it and checks a draft
// before it is sent.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'dart:math' as math;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'order_closed_rest.dart';
import 'purchase_match.dart';
import 'purchase_order_mail_settings.dart';
import 'purchase_order_receipt.dart';
import 'purchase_order_send.dart';

export 'order_closed_rest.dart';
export 'purchase_match.dart' show MatchBill, OrderBills;
export 'purchase_order_mail_settings.dart' show PurchaseOrderMailDraft, PurchaseOrderMailSettings;
export 'purchase_order_send.dart';

/// Where an order stands. Only a draft is edited; received and cancelled
/// are final.
enum PurchaseOrderState {
  draft('draft'),
  sent('sent'),
  partlyReceived('partly_received'),
  received('received'),
  cancelled('cancelled'),

  /// Partly received, and its rest closed: nothing more is expected. The server keeps the state and marks the order.
  closed('closed'),

  /// #3730 — a state a newer server sent and this app does not know: the
  /// order is read (its text is kept in [PurchaseOrder.stateWire]) and
  /// allows nothing — never an editable draft.
  unknown('');

  const PurchaseOrderState(this.wire);
  final String wire;

  static PurchaseOrderState of(String wire) => values.firstWhere(
    (s) => s != unknown && s.wire == wire,
    orElse: () => unknown,
  );

  /// Still open: sent, partly received, or a draft. An unknown state is
  /// not open: nothing is cancelled on a guess.
  bool get open => this == draft || this == sent || this == partlyReceived;
}

/// One line: a catalogue item or free text, how many, in what unit, at what
/// unit price (minor units, before VAT) and VAT rate.
class PurchaseOrderLine {
  PurchaseOrderLine({
    required this.lineNo,
    required this.description,
    required this.quantity,
    required this.unitPriceCents,
    this.serviceId,
    this.unit = '',
    this.vatRatePercent,
    this.vatRateId,
    ExactQuantity? receivedQuantity,
    ExactQuantity? rejectedQuantity,
  }) : receivedQuantity = receivedQuantity ?? ExactQuantity.zero,
       rejectedQuantity = rejectedQuantity ?? ExactQuantity.zero;

  factory PurchaseOrderLine.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase order line');
    return PurchaseOrderLine(
      lineNo: r.integer('line_no'),
      serviceId: r.stringOrNull('service_id'),
      description: r.stringOr('description'),
      quantity: r.doubleOrNull('quantity') ?? 0,
      unit: r.stringOr('unit'),
      unitPriceCents: r.integer('unit_price_cents'),
      vatRatePercent: r.doubleOrNull('vat_rate_percent'),
      vatRateId: r.stringOrNull('vat_rate_id'),
      receivedQuantity: orderQuantityOf(r.raw('received_quantity')),
      rejectedQuantity: orderQuantityOf(r.raw('rejected_quantity')),
    );
  }

  final int lineNo;
  final String? serviceId;
  final String description;
  final double quantity;
  final String unit;
  final int unitPriceCents;

  /// Null when the order does not state it.
  final double? vatRatePercent;

  /// The rate that was picked, when the line names one (#4479); a line stored before holds its percent alone.
  final String? vatRateId;

  /// Whether the line names a VAT rate, also one of 0 percent; a line without VAT names none.
  bool get statesVat => vatRateId != null || vatRatePercent != null;

  /// What arrived of the line, exactly (#4963).
  final ExactQuantity receivedQuantity;

  /// #4968 -- what was refused at the door: never received, never put away, never charged.
  final ExactQuantity rejectedQuantity;

  /// #4963 -- what was ordered, exactly: what a delivery is checked against (purchase_match.dart).
  ExactQuantity get ordered => orderQuantityOf(quantity);

  /// The line before VAT, rounded to the minor unit.
  int get netCents => (quantity * unitPriceCents).round();

  /// What the match reads of the line: its accepted goods at the ordered price (#4968, purchase_match.dart).
  AcceptedLine get accepted => (accepted: receivedQuantity, unitPriceCents: unitPriceCents);

  /// Its VAT at the stated rate; 0 when none is stated.
  int get vatCents => vatOn(netCents);

  /// The VAT of [net], a part of the line, at the stated rate; 0 when none is stated.
  int vatOn(int net) => ((net * (vatRatePercent ?? 0)) / 100).round();
}

/// One order as the server holds it.
class PurchaseOrder {
  const PurchaseOrder({
    required this.id,
    required this.reference,
    required this.supplierId,
    required this.supplierName,
    required this.state,
    required this.currency,
    required this.revision,
    required this.lines,
    this.expectedOn,
    this.note = '',
    this.recipientEmail = '',
    this.sentAt,
    this.sentVia,
    this.cancelledAt,
    this.cancelReason = '',
    this.closeReason = '',
    this.createdAt,
    this.stateWire = '',
    this.documentNumber,
    this.projectId,
  });

  /// Reads `purchase_order_json` (0681) and a table row with its lines and
  /// supplier embedded.
  factory PurchaseOrder.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'purchase order');
    final supplier = r.objectOrNull('suppliers');
    final lines = [
      for (final key in const ['lines', 'purchase_order_lines'])
        for (final l in r.listOrAbsent(key)) PurchaseOrderLine.fromJson(l),
    ]..sort((a, b) => a.lineNo.compareTo(b.lineNo));
    return PurchaseOrder(
      id: r.string('id'),
      reference: r.stringOr('reference'),
      supplierId: r.string('supplier_id'),
      supplierName:
          r.stringOrNull('supplier_name') ?? supplier?.stringOr('name') ?? '',
      state: r.stringOrNull('closed_at') != null
          ? PurchaseOrderState.closed
          : PurchaseOrderState.of(r.stringOr('state', 'draft')),
      stateWire: r.stringOr('state', 'draft'),
      currency: r.stringOr('currency'),
      revision: r.integer('revision'),
      lines: lines,
      expectedOn: DateTime.tryParse(r.stringOr('expected_on')),
      note: r.stringOr('note'),
      recipientEmail: r.stringOr('recipient_email'),
      sentAt: DateTime.tryParse(r.stringOr('sent_at')),
      sentVia: r.stringOrNull('sent_via'),
      cancelledAt: DateTime.tryParse(r.stringOr('cancelled_at')),
      cancelReason: r.stringOr('cancel_reason'),
      closeReason: r.stringOr('close_reason'),
      documentNumber: r.stringOrNull('document_number'),
      projectId: r.stringOrNull('project_id'),
      createdAt: DateTime.tryParse(
        r.stringOrNull('created_at') ?? r.stringOr('created_datetime'),
      ),
    );
  }

  final String id;

  /// The order's own identity, `YYYY-NNNN`, given at creation: what links its receipts, never shown as its number.
  final String reference;

  /// #5002 -- the number of the purchase-order series, drawn when the order was sent; null on a draft and on an
  /// order sent before the series (which shows its [reference]).
  final String? documentNumber;

  /// The project it was ordered for; null for none.
  final String? projectId;

  /// #5002 -- the number the order shows and prints: its series number once sent, its earlier number for an order sent
  /// before the series; null for a draft, which shows that it is one.
  String? get shownNumber => documentNumber ?? (state == PurchaseOrderState.draft ? null : reference);
  final String supplierId;
  final String supplierName;
  final PurchaseOrderState state;

  /// The state as the server wrote it: what an [PurchaseOrderState.unknown]
  /// order shows ('' for an order built here).
  final String stateWire;
  final String currency;
  final int revision;
  final List<PurchaseOrderLine> lines;
  final DateTime? expectedOn;
  final String note;

  /// Where the order is e-mailed; '' when it is only printed.
  final String recipientEmail;
  final DateTime? sentAt;

  /// `print`, `email` or `linked` once sent.
  final String? sentVia;

  /// Whether the order was placed by accepting what a linked supplier proposed, so that it was neither printed nor e-mailed.
  bool get orderedThroughLink => sentVia == 'linked';
  final DateTime? cancelledAt;
  final String cancelReason;

  /// Why the rest was closed; '' while it is open.
  final String closeReason;
  final DateTime? createdAt;

  int get netCents => lines.fold(0, (s, l) => s + l.netCents);
  int get vatCents => lines.fold(0, (s, l) => s + l.vatCents);
  int get totalCents => netCents + vatCents;

  /// What was received of what was ordered; null when the lines are counted in several units.
  RestCount? get receivedCount =>
      restCountOf([for (final l in lines) (unit: l.unit.trim(), done: l.receivedQuantity, ordered: l.ordered)]);

  /// Whether the order has a rest to close: a part of it was kept, and more is expected.
  bool get restClosable =>
      state == PurchaseOrderState.partlyReceived && lines.any((l) => l.receivedQuantity > ExactQuantity.zero);

  /// What the accepted goods come to at the ordered prices, before VAT: what a bill is matched against (#4968).
  int get acceptedCents => acceptedGoodsCents([for (final l in lines) l.accepted]);

  /// Whether any line names a VAT rate: else the order says nothing of VAT in a business that charges none.
  bool get statesVat => lines.any((l) => l.statesVat);

  /// A draft whose recipient is an address it can be e-mailed to.
  bool get emailable =>
      state == PurchaseOrderState.draft && isOrderEmail(recipientEmail);
}

/// One line of a draft.
class PurchaseOrderLineDraft {
  const PurchaseOrderLineDraft({
    required this.quantity,
    required this.unitPriceCents,
    this.serviceId,
    this.description = '',
    this.unit = '',
    this.vatRatePercent,
    this.vatRateId,
    this.vatDecided = true,
  });

  final String? serviceId;
  final String description;
  final double quantity;
  final String unit;
  final int unitPriceCents;
  final double? vatRatePercent;

  /// The rate the person picked: the server reads the percent from it (#4479).
  final String? vatRateId;

  /// #5226 -- whether the line's VAT was decided: a rate, or "No VAT" picked on purpose. A new line that names no rate yet is
  /// undecided, never read as no VAT; a line already stored is decided. The form sends nothing of it.
  final bool vatDecided;

  /// The line before VAT, rounded to the minor unit; 0 while its quantity
  /// or price is not a valid entry (the form says so under the field).
  int get netCents => quantity > 0 && unitPriceCents >= 0
      ? (quantity * unitPriceCents).round()
      : 0;

  /// Its VAT at the stated rate; 0 when none, or an invalid one, is stated.
  int get vatCents => switch (vatRatePercent) {
    final r? when r >= 0 && r < 100 => ((netCents * r) / 100).round(),
    _ => 0,
  };

  Map<String, Object?> toJson() => {
    'service_id': ?serviceId,
    'description': description.trim(),
    'quantity': quantity,
    'unit': unit.trim(),
    'unit_price_cents': unitPriceCents,
    'vat_rate_id': ?vatRateId,
    if (vatRateId == null) 'vat_rate_percent': ?vatRatePercent,
  };
}

/// Why a draft cannot be saved; the form shows each under its field.
/// #4419 — the order bounds the server checks (0681): its lines, and a
/// line's quantity. Pinned to the SQL by test/lint/mirrored_bounds_test.dart.
abstract final class PurchaseOrderLimits {
  static const int maxLines = 200;
  static const int maxQuantity = 1000000;
}

/// Whether [quantity] has at most the six decimals an order line keeps (the stock ledger's scale): it is its own
/// rounding to six decimals. 0.123456 is; 0.1234567 and a binary float's noise, 0.19999999999999998, are not.
bool _withinQuantityScale(double quantity) => (quantity * _micro).roundToDouble() / _micro == quantity;

final double _micro = math.pow(10, exactQuantityScale).toDouble();

enum PurchaseOrderProblem {
  noSupplier,
  noLines,
  lineDescription,
  lineQuantity,

  /// A quantity with more than the six decimals the server keeps (DKX12 'scale').
  lineQuantityDecimals,
  linePrice,
  lineVatRate,

  /// #5226 -- the line's VAT is neither a rate nor "No VAT" chosen on purpose.
  lineVatUndecided,
  recipientEmail,
}

/// What the order form collects; saved by `save_purchase_order_v1`.
class PurchaseOrderDraft {
  const PurchaseOrderDraft({
    required this.supplierId,
    required this.lines,
    this.orderId,
    this.expectedRevision = 0,
    this.expectedOn,
    this.note = '',
    this.recipientEmail = '',
    this.project,
  });

  final String? orderId;
  final int expectedRevision;
  final String? supplierId;
  final List<PurchaseOrderLineDraft> lines;
  final DateTime? expectedOn;
  final String note;
  final String recipientEmail;

  /// The project the person chose, its id null for none; null where nothing is said of it: the order keeps its own.
  final ({String? id})? project;

  /// What the lines come to before VAT, its VAT and both together: the
  /// summary beside the form, which the server recomputes on save.
  int get netCents => lines.fold(0, (s, l) => s + l.netCents);
  int get vatCents => lines.fold(0, (s, l) => s + l.vatCents);
  int get totalCents => netCents + vatCents;

  /// What the server would refuse, checked first so the form can say it
  /// under the field.
  Set<PurchaseOrderProblem> get problems => {
    if (supplierId == null || supplierId!.isEmpty)
      PurchaseOrderProblem.noSupplier,
    if (lines.isEmpty || lines.length > PurchaseOrderLimits.maxLines)
      PurchaseOrderProblem.noLines,
    for (final l in lines) ...{
      if (l.serviceId == null && l.description.trim().isEmpty)
        PurchaseOrderProblem.lineDescription,
      if (l.quantity <= 0 || l.quantity > PurchaseOrderLimits.maxQuantity)
        PurchaseOrderProblem.lineQuantity
      else if (!_withinQuantityScale(l.quantity))
        PurchaseOrderProblem.lineQuantityDecimals,
      if (l.unitPriceCents < 0) PurchaseOrderProblem.linePrice,
      if (l.vatRatePercent case final r? when r < 0 || r >= 100)
        PurchaseOrderProblem.lineVatRate,
      if (!l.vatDecided && l.vatRateId == null && l.vatRatePercent == null)
        PurchaseOrderProblem.lineVatUndecided,
    },
    if (recipientEmail.trim().isNotEmpty && !isOrderEmail(recipientEmail))
      PurchaseOrderProblem.recipientEmail,
  };

  Map<String, Object?> toPayload() => {
    'order_id': ?orderId,
    'supplier_id': supplierId,
    'expected_on': switch (expectedOn) {
      final d? => isoDay(d),
      null => null,
    },
    'note': note.trim(),
    'recipient_email': recipientEmail.trim(),
    if (project case (:final id)) 'project_id': id,
    'lines': [for (final l in lines) l.toJson()],
  };
}

/// The order's PDF and its words, for the e-mail.
typedef PurchaseOrderMail = ({
  String subject,
  String text,
  String pdfBase64,
  String fileName,
});

/// Reads and writes the space's purchase orders. Every call is authorized
/// on the server.
abstract interface class PurchaseOrderRepository {
  /// The space's orders, the latest first.
  Future<List<PurchaseOrder>> fetchOrders(String workspaceId);

  /// Creates or edits a draft; the same [requestId] replays its answer.
  Future<PurchaseOrder> save(
    String workspaceId,
    String requestId,
    PurchaseOrderDraft draft,
  );

  /// A printed draft handed to its supplier is sent.
  Future<PurchaseOrder> markSent(
    String workspaceId,
    String orderId,
    int revision,
    String requestId,
  );

  /// Cancels an order that is not received, with [reason].
  Future<PurchaseOrder> cancel(
    String workspaceId,
    String orderId,
    int revision,
    String reason,
    String requestId,
  );

  /// Closes the rest of a partly received order, with [reason].
  Future<PurchaseOrder> closeRest(
    String workspaceId,
    String orderId,
    int revision,
    String reason,
    String requestId,
  );

  /// The space's e-mail attempts, the latest first.
  Future<List<PurchaseOrderSend>> fetchSends(String workspaceId);

  /// How the space e-mails its orders; null before it is configured.
  Future<PurchaseOrderMailSettings?> fetchMailSettings(String workspaceId);

  Future<PurchaseOrderMailSettings> saveMailSettings(
    String workspaceId,
    PurchaseOrderMailDraft draft,
  );

  /// E-mails [order] under [attemptId]; the same id never sends twice.
  Future<PurchaseOrderSend> sendByEmail(
    String workspaceId,
    PurchaseOrder order,
    String attemptId,
    PurchaseOrderMail mail,
  );

  /// A person decides an unconfirmed attempt.
  Future<PurchaseOrderSend> resolveSend(
    String workspaceId,
    String attemptId, {
    required bool delivered,
  });

  /// The space's deliveries, the latest first.
  Future<List<PurchaseOrderReceipt>> fetchReceipts(String workspaceId);

  /// Records a delivery; the same [requestId] replays its answer.
  Future<PurchaseOrder> recordReceipt(
    String workspaceId,
    String requestId,
    PurchaseOrderReceiptDraft draft,
  );

  /// Names [orderId] as the order a draft supplier bill charges; null
  /// unlinks it.
  Future<void> linkBill(String workspaceId, String purchaseId, String? orderId);

  /// #4964 -- the order the supplier bill [purchaseId] charges; null when it charges none (or the reader may not see it).
  Future<String?> billOrderId(String workspaceId, String purchaseId);

  /// #4964 -- [orderId] with its deliveries and every bill and credit note charging it, with their lines.
  Future<OrderBills?> fetchOrderBills(String workspaceId, String orderId);
}
