// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- a sales order as the server answers it (1115): what a billing
// customer ordered, with its revisions (a confirmed revision is its frozen
// content, never changed). It reads as the quote reads: a draft has no total
// (its number it takes when created, #4996), a confirmed revision carries the totals the real issuer froze.
// Nothing here computes an amount.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/failure/app_failure.dart';
import 'billing_customer.dart' show BillingPartyDraft;
import 'customer_order_header.dart';
import 'customer_order_payment.dart';
import 'customer_order_revision.dart';
import 'customer_order_row.dart';
import 'customer_order_status.dart';
import 'customer_order_type.dart';
import 'order_closed_rest.dart';
import 'order_dates.dart';
import 'order_delivery.dart';
import 'order_deposit.dart';
import 'order_results.dart';
import 'quote_conversion.dart';
import 'quote_deposit.dart';
import 'sales_list.dart';
import 'standalone_invoice.dart';

// an order's one-time customer is written with the customer form's party and checked by its rules
export 'billing_customer.dart' show BillingPartyDraft, validateBillingParty;
// what the customer calls the articles of its lines
export 'customer_item_code.dart';
// the header store of a revision, and how the order is paid
export 'customer_order_header.dart';
export 'customer_order_payment.dart';
// one revision of an order
export 'customer_order_revision.dart';
export 'customer_order_row.dart' hide rowTotals;
// where orders stand: the counts of the list and the story of one order
export 'customer_order_status.dart';
// what kind an order is
export 'customer_order_type.dart';
export 'delivery_destination.dart' show lineDestinations;
export 'document_handover.dart';
// the goods lines an order delivers
export 'goods_abroad.dart';
export 'goods_delivery.dart' show DeliverableLine, goodsLinesOfQuote;
// the quote line each order line came from, and the days of an order and its lines
export 'order_closed_rest.dart';
export 'order_collective.dart';
export 'order_dates.dart';
export 'order_delivery.dart';
export 'order_deposit.dart';
export 'order_discount.dart';
export 'order_line_origin.dart';
export 'order_payments_left_out.dart';
// what a save, a confirmation or a conversion answers
export 'order_results.dart';
// the line an order carries, for whoever reads an order (the Demo's orders among them)
export 'quote_conversion.dart';
// whether an order may be delivered in parts: what each level says, and the business's own setting
export 'sales_list.dart' hide SalesListRules, salesListPageOf;
export 'sales_policy.dart';
export 'sales_policy_setting.dart';
export 'standalone_invoice.dart' show DocumentCharge, DocumentTerms, StandaloneLine;

/// How many calendar days after its order day an order may be wanted: the server refuses a later day (1115,
/// `requested_on`).
const orderLongestWaitDays = 366;

/// An order with its revisions.
@immutable
class CustomerOrder {
  const CustomerOrder({
    required this.id,
    required this.subjectId,
    required this.reference,
    required this.status,
    required this.revisions,
    this.originQuoteId,
    this.originQuoteReference,
    this.cancelReason = '',
    this.invoice,
    this.goodsToDeliver = false,
    this.hasOpenChange = false,
    this.type = OrderType.sales,
    this.returnsOrderId,
    this.returnsOrderReference,
    this.projectId,
    this.projectTitle,
    this.payment = OrderPayment.none,
    this.ship = OrderShipDates.none,
    this.delivery,
    this.closed,
    this.deposit,
  });

  factory CustomerOrder.fromJson(Object? raw) {
    final r = JsonReader.of(raw, context: 'customer order');
    final status = OrderStatus.of(r.string('status'));
    if (status == null) {
      throw FormatException('unknown order status: ${r.string('status')}');
    }
    return CustomerOrder(
      id: r.string('order_id'),
      subjectId: r.string('subject_id'),
      reference: r.stringOrNull('reference'),
      status: status,
      revisions: r.objects('revisions', OrderRevision.fromJson),
      originQuoteId: r.stringOrNull('origin_quote_id'),
      originQuoteReference: r.stringOrNull('origin_quote_reference'),
      cancelReason: r.stringOr('cancel_reason'),
      goodsToDeliver: r.isTrue('goods_to_deliver'),
      hasOpenChange: r.isTrue('has_open_change'),
      type: OrderType.of(r.stringOrNull(OrderTypeKeys.type)),
      returnsOrderId: r.stringOrNull(OrderTypeKeys.returnsOrder),
      returnsOrderReference: r.stringOrNull('returns_order_reference'),
      projectId: r.stringOrNull(OrderTypeKeys.project),
      projectTitle: r.stringOrNull('project_title'),
      payment: OrderPayment.fromJson(r.objectOrNull('payment')),
      ship: OrderShipDates.fromJson(r),
      delivery: OrderDelivery.fromJson(r.objectOrNull('delivery')),
      closed: OrderClosedRest.fromJson(r.objectOrNull('closed')),
      deposit: QuoteDeposit.maybeFromJson(r.objectOrNull('deposit')),
      invoice: switch (r.objectOrNull('invoicing')) {
        final i? => (id: i.string('invoice_id'), number: i.stringOrNull('number')),
        null => null,
      },
    );
  }

  final String id;

  /// The billing customer (the financial subject) who ordered.
  final String subjectId;

  /// #4996 — taken when the order is created; null only from a server before 1160.
  final String? reference;
  final OrderStatus status;
  final List<OrderRevision> revisions;

  /// The quote the order was made from, when it was.
  final String? originQuoteId;

  /// #4623 SO2 -- the number of that quote.
  final String? originQuoteReference;

  /// The deposit that stands on the quote the order was made from; null without one.
  final QuoteDeposit? deposit;

  /// The closed rest; null while the order may still deliver all of it.
  final OrderClosedRest? closed;

  /// Whether the order has a rest to close: a part was delivered, and nothing was invoiced nor is being changed.
  bool get restClosable =>
      status == OrderStatus.confirmed && closed == null && invoice == null && draft == null &&
      delivery?.state == OrderDeliveryState.partial;

  /// Whether the order can be cancelled: it stands, its rest is not closed, and nothing of a delivery counts any more. Goods that
  /// all came back to be sent again do not count.
  bool get cancellable =>
      status == OrderStatus.confirmed && closed == null &&
      !(delivery?.lines.any((l) => l.delivered > ExactQuantity.zero) ?? false);

  /// Why a cancelled order was cancelled, as the issuer wrote it.
  final String cancelReason;

  /// #4623 SO3 -- the one invoice the order became, when it did.
  final ({String id, String? number})? invoice;

  /// #4623 SO4 -- goods of the order are left to deliver (the server counts the deliveries of its whole chain).
  final bool goodsToDeliver;

  /// A confirmed order whose amendment is open: the confirmed revision still
  /// holds, the change waits to be confirmed or discarded (the server says so).
  final bool hasOpenChange;

  /// What kind of order it is; a server before the kinds answers none, read as a sales order.
  final OrderType type;

  /// A return order: the order it takes goods back from, and that order's number.
  final String? returnsOrderId;
  final String? returnsOrderReference;

  /// A project order: the project it is for, and the project's title.
  final String? projectId;
  final String? projectTitle;

  /// Whether the order's invoice was paid, as the server reads it from the invoice; none while there is no invoice
  /// (and from a server before the payment state).
  final OrderPayment payment;

  /// The order's own ship day, the version a change of it names, and whether the order is late.
  final OrderShipDates ship;

  /// What the order delivered and what is left, line by line; null when it delivers no goods.
  final OrderDelivery? delivery;

  /// Goods are left to deliver, by the server's figures and in a state this app knows.
  bool get somethingLeft =>
      movesGoods && closed == null && delivery != null && delivery!.state != OrderDeliveryState.unknown &&
      delivery!.lines.any((l) => !l.left.isZero);

  /// The header of the working draft with the order's kind in it, so a save
  /// sends the kind the order has unless the issuer changes it.
  CustomerOrderHeader get draftHeader => (draft?.header ?? const CustomerOrderHeader()).withKind(
    type,
    returnsOrderId: returnsOrderId,
    projectId: projectId,
  );

  /// Whether the kind is fixed: it is from the first confirmation on.
  bool get typeFixed => revisions.any((r) => r.confirmed);

  /// Goods leave on deliveries of the order and it is invoiced: every kind but a return order, which is a document only.
  bool get movesGoods => type != OrderType.returnOrder;

  /// The revision an edit works on: the open draft, else none.
  OrderRevision? get draft => revisions.where((r) => !r.confirmed).lastOrNull;

  /// The revision in force: the latest confirmed, not superseded.
  OrderRevision? get current => revisions.where((r) => r.confirmed && !r.superseded).lastOrNull;

  /// Whether the issuer can still act on it: a draft or a confirmed order.
  bool get openForActions => status == OrderStatus.draft || status == OrderStatus.confirmed;

  /// What the list shows: the working draft, else the revision in force.
  OrderRevision? get shown => draft ?? current ?? revisions.lastOrNull;
}

/// What the issuer enters for a draft revision.
@immutable
class OrderDraftInput {
  const OrderDraftInput({
    required this.subjectId,
    required this.lines,
    this.orderedOn,
    this.requestedOn,
    this.buyerReference = '',
    this.notes = '',
    this.terms,
    this.header,
    this.oneTimeParty,
    this.requestId,
  });

  /// The customer who ordered; null only for a new order of a customer met once, whom [oneTimeParty] makes.
  final String? subjectId;

  /// The party of a customer met once, entered on the order in place of a customer: the first save makes that
  /// customer, a later save of a draft never confirmed edits it. Null: the order names [subjectId].
  final BillingPartyDraft? oneTimeParty;

  /// The request a new order is made by: sent again after a lost answer, it makes the order, and its customer met once,
  /// one time. Null for a save of an order that is there.
  final String? requestId;
  final List<StandaloneLine> lines;

  /// The header fields to save; null keeps the header the draft holds.
  final CustomerOrderHeader? header;

  /// #4712 -- the terms the order names; null: none is named (the business keeps no profiles).
  final DocumentTerms? terms;

  /// Null: the business's today.
  final DateTime? orderedOn;

  /// Null: the customer asked for no day.
  final DateTime? requestedOn;
  final String buyerReference;
  final String notes;

  /// What a save sends of the order itself: everything but the terms, which are written on the order saved.
  Map<String, Object?> toWire() => {
    'p_subject': subjectId,
    'p_ordered_on': orderedOn == null ? null : isoDay(orderedOn!),
    'p_requested_on': requestedOn == null ? null : isoDay(requestedOn!),
    'p_buyer_reference': buyerReference,
    'p_notes': notes,
    'p_lines': [for (final l in lines) l.toDatedWire()],
    'p_header': header?.toWire(),
    // a customer met once: sent only then, so every other save stays the call an older server answers
    if (oneTimeParty case final party?) 'p_one_time_party': party.toWire(),
  };

  /// What the order says, as one comparable text.
  String get content => jsonEncode({...toWire(), 'terms': terms?.profileId});

  /// The same order, made by the request [id].
  OrderDraftInput madeBy(String id) => OrderDraftInput(
    subjectId: subjectId,
    lines: lines,
    orderedOn: orderedOn,
    requestedOn: requestedOn,
    buyerReference: buyerReference,
    notes: notes,
    terms: terms,
    header: header,
    oneTimeParty: oneTimeParty,
    requestId: id,
  );
}

/// What the server refused, by its own code: an order refuses with the codes of the quotes (1115).
enum OrderRefusalKind {
  /// DKQ02: the draft changed since it was read.
  stale,

  /// DKQ08: the invoice differs from what the order froze: it is reviewed first (#4623 SO3).
  needsReview,

  /// DKQ01, DKQ03, DKQ05: the order is unknown, or in a state that does not allow this.
  state,

  /// DKQ03 with the detail `buyer_done`: the linked buyer's own order is complete or closed, so this one is not cancelled.
  buyerDone,

  /// DKQ06 (or DKI01): the order is not complete; [OrderRefusal.missing] names what.
  incomplete,

  /// DKQ13: a configured price moved since the draft was saved; [OrderRefusal.missing] says which ([LinePriceChange]).
  pricesChanged,

  /// DKQ14: the discount on the order is above the most the business allows, which [OrderRefusal.missing] names
  /// ([orderDiscountMostRefused]).
  discountTooHigh,

  /// DKQ15: the goods are delivered and the order has no address for them.
  addressMissing,

  /// DKQ16: the rest of the order is not closed, or the order is closed; [OrderRefusal.missing] starts with one of
  /// [RestRefusalWords].
  restKept,

  /// DKQ10: orders are switched off in this business.
  featureOff,

  /// DKN01 / DKQ07: not allowed (right, or an assistant session).
  notAllowed,

  /// DKQ11: a return order is a document only: no goods are delivered on it and it is not invoiced.
  returnNotMoved,

  /// DKQ12: a return line names a line not on the order returned, or takes back more than was delivered and not
  /// returned yet.
  returnExceeds,

  /// DKC18: the payments of the order would pass its total; [OrderRefusal.missing] says what can still be recorded, in
  /// minor units.
  advanceTooHigh,

  /// DKQ23: a deposit invoice of the order is unpaid; [OrderRefusal.missing] holds its number and what is open.
  depositUnpaid,

  /// DKQ02 on a payment: the VAT of its deposit invoice changed since it was shown.
  depositVatChanged,

  /// DKQ16 on a confirmation: the change goes below the deposits that stand; [OrderRefusal.missing] says by how much.
  belowDeposits,

  /// DKQ03 on a payment: the order's invoice is in a collective invoice; [OrderRefusal.missing] holds its number.
  collected,
}

/// The fact the server names when the party of a customer met once is refused: it is no object, it is sent beside a
/// customer, or it has neither a name nor a company.
const oneTimePartyFact = 'one_time_party';

class OrderRefusal implements TypedRefusal {
  const OrderRefusal(this.kind, {this.missing = const []});

  final OrderRefusalKind kind;

  /// The facts the server named (`requested_on`, `line_1_quantity`...), if any.
  final List<String> missing;

  @override
  String toString() => 'OrderRefusal($kind, $missing)';
}

/// The server's reads and writes of sales orders.
abstract interface class CustomerOrderRepository
    implements OrderShipDatesWriter, OrderPaymentRecorder, OrderDepositWork, OrderRestCloser, OrderSupplyReader {
  /// A page of the list of the orders that [query] asks for, after the row [after] names (the [SalesListPage.next] of the page
  /// before, sent back unchanged). [known] is what an older server's orders do not say; with [fresh] false the orders such a
  /// server answered last will do: only the question is another.
  Future<SalesListPage<CustomerOrderRow>> ordersPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  });

  /// What a server that knows no [ordersPage] answers, and asked of no other: every order whole.
  ///
  /// The orders of the business, newest first, only those in [status] and of
  /// the kind [type] when they are given, and only the late ones with [late], with the count of every state over
  /// all the orders of that kind (of every kind without [type]).
  Future<CustomerOrderList> orders(String workspaceId, {OrderStatus? status, OrderType? type, bool late = false});

  /// Who moved [orderId] and when, a page of [limit] events at a time, newest first, as the server reads it from the
  /// order's own rows; [before] is the [OrderHistoryPage.next] of the page shown last, null for the newest.
  Future<OrderHistoryPage> history(
    String workspaceId,
    String orderId, {
    int limit = orderHistoryPageSize,
    Map<String, Object?>? before,
  });

  Future<CustomerOrder> orderById(String workspaceId, String orderId);

  /// Every line of the business's orders with something left to deliver, the earliest day wanted first.
  Future<List<OrderBacklogLine>> backlog(String workspaceId);

  /// Creates an order ([orderId] null) or edits its working draft at [expectedVersion].
  Future<OrderSaved> saveDraft(
    String workspaceId, {
    required OrderDraftInput input,
    String? orderId,
    int? expectedVersion,
  });

  /// Freezes [revision] at [version]; the first confirmation takes the reference.
  Future<OrderConfirmed> confirm(
    String workspaceId,
    String orderId, {
    required int revision,
    required int version,
  });

  /// Opens a new working draft revision of a confirmed order.
  Future<OrderSaved> amend(String workspaceId, String orderId);

  /// Cancels a confirmed order that was not invoiced, with the issuer's [reason].
  Future<void> cancel(String workspaceId, String orderId, {required String reason});

  /// Discards the working draft; an order never confirmed is gone with it.
  Future<void> discardDraft(String workspaceId, String orderId);

  /// #4623 SO2 -- the order of the accepted quote [quoteId]: a draft with its customer and lines, or the order the
  /// quote already has. One quote, at most one order.
  Future<OrderFromQuote> fromQuote(String workspaceId, String quoteId);

  /// #4623 SO3 -- the invoice draft of the confirmed order for the dates, and the real issuer's preview of it, set against
  /// the total the order froze (the shape of a quote's conversion).
  Future<QuoteConversionPrep> prepareInvoice(
    String workspaceId,
    String orderId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  });

  /// Issues the order's one invoice under [requestId]; asked again, it answers the same invoice.
  Future<QuoteConverted> invoice(
    String workspaceId,
    String orderId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  });
}
