// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- a sales order as the server answers it (1115): what a billing
// customer ordered, with its revisions (a confirmed revision is its frozen
// content, never changed). It reads as the quote reads: a draft has no total
// (its number it takes when created, #4996), a confirmed revision carries the totals the real issuer froze.
// Nothing here computes an amount.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../core/failure/app_failure.dart';
import 'customer_order_status.dart';
import 'customer_order_type.dart';
import 'customer_quote.dart' show QuoteTotals;
import 'customer_quote_lines.dart';
import 'quote_conversion.dart';
import 'standalone_invoice.dart';

// where orders stand: the counts of the list and the story of one order
export 'customer_order_status.dart';
// what kind an order is
export 'customer_order_type.dart';
// the line an order carries, for whoever reads an order (the Demo's orders among them)
export 'quote_conversion.dart';
export 'standalone_invoice.dart' show DocumentTerms, StandaloneLine;

/// How many calendar days after its order day an order may be wanted: the server refuses a later day (1115,
/// `requested_on`).
const orderLongestWaitDays = 366;

/// Where an order stands, by the word the server stores. An order that was
/// confirmed is never deleted. The screens say [draft] as "Open".
enum OrderStatus {
  draft,
  confirmed,
  invoiced,
  cancelled;

  static OrderStatus? of(String wire) {
    for (final s in values) {
      if (s.name == wire) return s;
    }
    return null;
  }
}

/// The header store of an order revision: the fields of the order's header
/// that are keys of one object on the server rather than columns of their own.
/// It keeps every key it read, also one this app does not know yet, so an edit
/// sends back what it did not touch. A confirmed revision's header is frozen
/// with it; a key a revision does not carry reads as that field's default.
@immutable
class CustomerOrderHeader {
  const CustomerOrderHeader([this._values = const {}]);

  /// Reads the `header` of a revision; none (a server before the header store) is the empty header.
  factory CustomerOrderHeader.fromJson(Object? raw) =>
      raw is Map ? CustomerOrderHeader({for (final e in raw.entries) '${e.key}': e.value}) : const CustomerOrderHeader();

  final Map<String, Object?> _values;

  /// The header as `save_customer_order_draft_v1` takes it as `p_header`: every key held.
  Map<String, Object?> toWire() => {..._values};

  /// The kind of order this header names; none names a sales order.
  OrderType get type => OrderType.of(_values[OrderTypeKeys.type]);

  /// The order a return order takes goods back from, as this header names it.
  String? get returnsOrderId => switch (_values[OrderTypeKeys.returnsOrder]) {
    final String id => id,
    _ => null,
  };

  /// The header key of the order's currency, as the server names it (also in what it refuses).
  static const currencyKey = 'currency';

  /// The currency the header states, by its code; none: the server states the order's when the draft is saved.
  String? get currency => switch (_values[currencyKey]) { final String code => code, _ => null };

  /// The project a project order is for, as this header names it.
  String? get projectId => switch (_values[OrderTypeKeys.project]) {
    final String id => id,
    _ => null,
  };

  /// This header naming the order's kind whole: [type] with the order returned
  /// (a return order) or the project (a project order), and the other one
  /// named as none, so the server reads exactly this kind. The other keys stay.
  CustomerOrderHeader withKind(OrderType type, {String? returnsOrderId, String? projectId}) => CustomerOrderHeader({
    ..._values,
    OrderTypeKeys.type: type.wire,
    OrderTypeKeys.returnsOrder: type == OrderType.returnOrder ? returnsOrderId : null,
    OrderTypeKeys.project: type == OrderType.project ? projectId : null,
  });
}

/// One revision of an order: the working draft (editable at its version) or a
/// confirmed one (frozen: the lines are its snapshot).
@immutable
class OrderRevision {
  const OrderRevision({
    required this.revision,
    required this.confirmed,
    required this.draftVersion,
    required this.orderedOn,
    required this.requestedOn,
    required this.buyerReference,
    required this.notes,
    required this.lines,
    required this.totals,
    required this.superseded,
    this.amounts = const [],
    this.frozen = const [],
    this.paymentTermProfileId,
    this.header = const CustomerOrderHeader(),
    this.currency,
  });

  factory OrderRevision.fromJson(JsonReader r) {
    final confirmed = r.stringOr('status') == 'confirmed';
    // A CONFIRMED revision is the invoice line snapshot the issuer froze,
    // decoded once by the package; the working draft keeps the lines as entered.
    final frozen = confirmed
        ? [
            for (final (i, l) in r.objects('lines', (row) => invoiceLineFromSnapshot(row.json)).indexed)
              requireFrozenLine(l, i),
          ]
        : const <InvoiceLine>[];
    final requested = r.stringOrNull('requested_on');
    return OrderRevision(
      revision: r.integer('revision'),
      confirmed: confirmed,
      draftVersion: r.integer('draft_version'),
      orderedOn: DateTime.parse(r.string('ordered_on')),
      requestedOn: requested == null ? null : DateTime.parse(requested),
      buyerReference: r.stringOr('buyer_reference'),
      notes: r.stringOr('notes'),
      lines: confirmed
          ? [for (final l in frozen) frozenQuoteLine(l, numbers: lineNumbersOf(r))]
          : r.objects('lines', StandaloneLine.fromJson),
      amounts: [for (final l in frozen) QuoteLineAmounts.of(l)],
      totals: r.objectOrNull('totals') == null ? null : QuoteTotals.fromJson(r.objectOrNull('totals')!),
      superseded: r.isTrue('superseded'),
      frozen: frozen,
      paymentTermProfileId: r.stringOrNull('payment_term_profile_id'),
      header: CustomerOrderHeader.fromJson(r.raw('header')),
      currency: r.stringOrNull(CustomerOrderHeader.currencyKey) ??
          r.objectOrNull('totals')?.stringOrNull(CustomerOrderHeader.currencyKey),
    );
  }

  final int revision;

  /// True for a confirmed (frozen) revision, false for the working draft.
  final bool confirmed;

  /// The version an edit of the working draft names; the server refuses a stale one.
  final int draftVersion;
  final DateTime orderedOn;

  /// The day the customer wants the goods or the work; null: none was asked.
  final DateTime? requestedOn;
  final String buyerReference;
  final String notes;
  final List<StandaloneLine> lines;

  /// What each line of a confirmed revision comes to (same order as [lines]).
  final List<QuoteLineAmounts> amounts;

  /// Null for a draft: its amounts exist only once the revision is confirmed.
  final QuoteTotals? totals;

  /// A newer revision was confirmed after this one.
  final bool superseded;

  /// The invoice line snapshots a confirmed revision froze; none for a draft.
  final List<InvoiceLine> frozen;

  /// #4712 -- the payment-term profile the revision names; null: the customer's.
  final String? paymentTermProfileId;

  /// The revision's header fields; a confirmed revision's are frozen with it.
  final CustomerOrderHeader header;

  /// The currency every price of the revision is in, as the server states it (a server before that: its totals'
  /// currency); null: none is said, and the reader takes the business's.
  final String? currency;
}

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
  });

  final String subjectId;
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
}

/// A saved or amended draft: its order, revision and the version to edit next.
@immutable
class OrderSaved {
  const OrderSaved({required this.orderId, required this.revision, required this.version});

  factory OrderSaved.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'customer order draft');
    return OrderSaved(
      orderId: r.string('order_id'),
      revision: r.integer('revision'),
      version: r.integer('version'),
    );
  }

  final String orderId;
  final int revision;
  final int version;
}

/// A confirmed revision: its reference (taken from the order series at the first confirmation).
@immutable
class OrderConfirmed {
  const OrderConfirmed({
    required this.orderId,
    required this.reference,
    required this.revision,
    required this.replayed,
  });

  factory OrderConfirmed.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'confirm_customer_order_v1');
    return OrderConfirmed(
      orderId: r.string('order_id'),
      reference: r.stringOr('reference'),
      revision: r.integer('revision'),
      replayed: r.isTrue('replayed'),
    );
  }

  final String orderId;
  final String reference;
  final int revision;
  final bool replayed;
}

/// #4623 SO2 -- the order of an accepted quote: made now, or the one it already has ([replayed]).
@immutable
class OrderFromQuote {
  const OrderFromQuote({required this.orderId, required this.replayed});

  factory OrderFromQuote.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'create_order_from_quote_v1');
    return OrderFromQuote(orderId: r.string('order_id'), replayed: r.isTrue('replayed'));
  }

  final String orderId;
  final bool replayed;
}

/// What the server refused, by its own code: an order refuses with the codes of the quotes (1115).
enum OrderRefusalKind {
  /// DKQ02: the draft changed since it was read.
  stale,

  /// DKQ08: the invoice differs from what the order froze: it is reviewed first (#4623 SO3).
  needsReview,

  /// DKQ01, DKQ03, DKQ05: the order is unknown, or in a state that does not allow this.
  state,

  /// DKQ06 (or DKI01): the order is not complete; [OrderRefusal.missing] names what.
  incomplete,

  /// DKQ10: orders are switched off in this business.
  featureOff,

  /// DKN01 / DKQ07: not allowed (right, or an assistant session).
  notAllowed,

  /// DKQ11: a return order is a document only: no goods are delivered on it and it is not invoiced.
  returnNotMoved,

  /// DKQ12: a return line names a line not on the order returned, or takes back more than was delivered and not
  /// returned yet.
  returnExceeds,
}

class OrderRefusal implements TypedRefusal {
  const OrderRefusal(this.kind, {this.missing = const []});

  final OrderRefusalKind kind;

  /// The facts the server named (`requested_on`, `line_1_quantity`...), if any.
  final List<String> missing;

  @override
  String toString() => 'OrderRefusal($kind, $missing)';
}

/// The server's reads and writes of sales orders.
abstract interface class CustomerOrderRepository {
  /// The orders of the business, newest first, only those in [status] and of
  /// the kind [type] when they are given, with the count of every state over
  /// all the orders of that kind (of every kind without [type]).
  Future<CustomerOrderList> orders(String workspaceId, {OrderStatus? status, OrderType? type});

  /// Who moved [orderId] and when, oldest first, as the server reads it from
  /// the order's own rows.
  Future<List<OrderEvent>> history(String workspaceId, String orderId);

  Future<CustomerOrder> orderById(String workspaceId, String orderId);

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
