// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rows of the Demo's in-memory sales orders -- an order, its revisions and
// what kind it is -- as the Demo's order repository (fake_customer_orders.dart)
// keeps them. The kind follows the server's rules: it is sent as keys of the
// header and kept on the order, a return order names a confirmed or invoiced
// order of the same customer and a project order its project, and the kind is
// fixed from the first confirmation on. The Demo does not count what a return
// order takes back against what was delivered: the server does. An order is
// read through demoOrderView, the shape the server answers.
import 'package:meta/meta.dart';

import 'demo_document_handover.dart' show demoLineAddressesJson;
import 'demo_line_prices.dart' show demoLinePricesJson;
import 'demo_order_delivery.dart';
import 'demo_orders_domain.dart';
import 'fake_customer_order_dates.dart';
import 'quotes/demo_frozen_line.dart' show demoFrozenVatTotals;
import 'quotes/demo_quote_rules.dart' show demoLinesMissing;

/// One Demo order: its customer, number, state, kind and revisions.
class DemoOrderRow {
  DemoOrderRow(this.id, this.subjectId);

  final String id;

  /// The customer; a draft goes with them when their record is joined into another.
  String subjectId;
  String? reference;
  OrderStatus status = OrderStatus.draft;
  String cancelReason = '';

  /// The closed rest, and the request that closed it; null while it is open.
  ({String reason, String requestId, RestCount? count})? closed;
  String? quoteId;
  String? quoteReference;
  ({String id, String? number})? invoice;
  final List<DemoOrderRevision> revisions = [];

  /// What kind of order it is; a sales order until a save names another.
  DemoOrderKind kind = const DemoOrderKind();

  /// What is said of the goods of a revision, as the orders of the space know it; null while nothing is asked about them.
  Map<String, Object?>? Function(DemoOrderRevision revision)? abroadOf;

  /// What the deposit that stands on its quote says, read anew at each view; null without one.
  Map<String, Object?>? deposit;

  /// What the space's money says of the payments and deposits of this order, read anew at each view; null without a money.
  Map<String, Object?>? prepaid;

  /// What the space's money says of the order's invoice, read anew at each view; null where the money does not hold that
  /// invoice, whose figures are then those a seed set.
  Map<String, Object?>? invoiced;

  /// #4880 -- the invoice draft prepared in the space's money, and the digest a changed total is reviewed against.
  String? draft;

  /// The revision of [draft] as it was last prepared: preparing it again edits that one.
  int? draftRevision;
  String digest = '';

  /// What was paid on an order's invoice that the space's money does not hold, in minor units; only a seed sets it.
  int paidMinor = 0;

  /// What credit notes that stand took off such an invoice, in minor units, and whether it was cancelled; only a seed
  /// sets them, as [paidMinor].
  int creditedMinor = 0;

  /// What of the order's invoice was given up after a part was paid, in minor units; only a seed sets it.
  int givenUpMinor = 0;
  bool invoiceVoided = false;

  /// The payments recorded from the order before its invoice, the first one first.
  final List<DemoOrderAdvance> advances = [];

  /// The ship days the seller promised, by line identity (`demoOrderShipKey` the order's own), at [shipVersion].
  final Map<String, DateTime> shipDates = {};
  int shipVersion = 0;

  /// The payment of the order's invoice, as the server answers it: none without an invoice; with one, what the money says
  /// of it ([invoiced]), else what a seed set: what was paid ([paidMinor], never above what is owed) and what is still open
  /// of the total of the revision in force, less its credit notes. A cancelled invoice counts for nothing. The advances are
  /// said beside it.
  Map<String, Object?> get paymentJson => {..._invoicePaymentJson, ..._advancesJson, ...?prepaid};

  /// What the confirmed payments recorded before the invoice still hold, and what awaits its confirmation.
  Map<String, Object?> get _advancesJson {
    final held = advances.where((a) => a.confirmed).toList();
    return {
      'advance_minor': held.fold<int>(0, (sum, a) => sum + a.amountMinor),
      'advance_pending_minor': advances.where((a) => !a.confirmed).fold<int>(0, (sum, a) => sum + a.amountMinor),
      'advances': [for (final a in held) {'payment_id': a.paymentId, 'left_minor': a.amountMinor}],
    };
  }

  /// The total of the revision in force, which its advances never pass.
  int get totalInForce =>
      revisions.lastWhere((r) => r.confirmed && !r.superseded, orElse: () => revisions.last).totalCents;

  Map<String, Object?> get _invoicePaymentJson {
    final i = invoice;
    if (i == null) return {'state': 'none', 'invoice_id': null, 'paid_minor': 0, 'open_minor': 0, 'given_up_minor': 0};
    if (invoiced case final said?) return said;
    final total = totalInForce;
    final owed = invoiceVoided ? 0 : total - creditedMinor.clamp(0, total);
    final paid = paidMinor.clamp(0, owed);
    final givenUp = givenUpMinor.clamp(0, owed - paid);
    final open = owed - paid - givenUp;
    return {
      'state': switch (open) {
        _ when invoiceVoided => 'void',
        _ when creditedMinor > 0 && owed == 0 => 'credited',
        0 when givenUp > 0 => 'given_up',
        0 => 'paid',
        _ => paid == 0 ? 'unpaid' : 'partly',
      },
      'invoice_id': i.id,
      'paid_minor': paid,
      'open_minor': open,
      'given_up_minor': givenUp,
    };
  }
}

/// One payment recorded from a Demo order before its invoice, under the request that recorded it. It waits for its
/// confirmation, as on the server, where the space's money knows it as the credit [creditId]; only a seed lays one down
/// confirmed.
class DemoOrderAdvance {
  DemoOrderAdvance({required this.paymentId, required this.requestId, required this.input, this.confirmed = false});

  final String paymentId;
  final String requestId;
  final OrderPaymentInput input;
  final bool confirmed;

  /// The credit in the ledger it became with its confirmation; null while it waits.
  String? creditId;

  /// What its deposit invoice could not be made for, by the issuer's keys; null when nothing was missing.
  List<String>? depositMissing;

  int get amountMinor => input.amountMinor;

  /// Whether [other] says the same payment, so that the same request is no other one.
  bool says(OrderPaymentInput other) =>
      input.amountMinor == other.amountMinor &&
      input.method == other.method &&
      input.paidOn == other.paidOn &&
      input.note == other.note;
}

/// One revision of a Demo order: the working draft or a confirmed one.
class DemoOrderRevision {
  DemoOrderRevision(this.revision, this.orderedOn, List<StandaloneLine> lines) : lines = [...lines];

  final int revision;
  DateTime orderedOn;
  DateTime? requestedOn;
  List<StandaloneLine> lines;

  /// The identities of the lines whose variant was still to be chosen when the draft was last saved.
  Set<String> variantsOpen = const {};
  String buyerReference = '';
  String notes = '';
  int version = 1;
  bool confirmed = false;

  /// When it was confirmed in this session; a seeded revision counts as confirmed the day it was ordered.
  DateTime? confirmedAt;
  bool superseded = false;
  int totalCents = 0;

  /// The customer's codes of the lines as the confirmation froze them; null when it was confirmed without any.
  Map<String, Object?>? customerCodes;
  String? termsProfileId;

  /// The header fields, as the server's header store keeps them.
  Map<String, Object?> header = {};

  /// The quote line each line came from, by line identity, in the shape of the server's `line_origins`: written when
  /// the order is made from a quote, kept by every save for the lines that stay, copied by an amendment.
  Map<String, Map<String, Object?>> origins = {};

  /// As the server keeps them on a save: each line its origin by its identity; a removed line takes its link with it.
  void keepOrigins() => origins = {for (final l in lines) l.lineId!: ?origins[l.lineId]};

  /// A new order's first revision takes [usual], its customer's usual method, as the server writes it: unless its
  /// first save [named] the method, as a method or as none.
  void takeUsualMethod(String? usual, {required bool named}) {
    if (!named && usual != null) {
      header[CustomerOrderHeader.paymentMethodKey] = usual;
    }
  }

  /// The invoice line snapshots of a confirmed revision.
  List<Map<String, Object?>> frozen = const [];

  /// The currency the revision is in: the one its header states, else the business's [business], as the server reads
  /// a revision that states none.
  String currencyOr(String business) => switch (header['currency']) {
    final String code => code,
    _ => business,
  };
}

/// What kind a Demo order is, with the order it returns or the project it is for.
@immutable
class DemoOrderKind {
  const DemoOrderKind({this.type = OrderType.sales, this.returnsOrderId, this.projectId});

  final OrderType type;
  final String? returnsOrderId;
  final String? projectId;

  /// The kind an order of this kind has after a save sending [header], as the
  /// server decides it: a header naming the kind gives it whole, one naming
  /// only the order returned or the project changes that one, none keeps it.
  /// Refused as the server refuses: a return order without its order or
  /// another kind with one, a project order without its project or another kind
  /// with one (incomplete); a change while [fixed], after the first
  /// confirmation (state). [returnable] says whether an order of the business
  /// may be returned by this order's customer.
  DemoOrderKind after(
    CustomerOrderHeader? header, {
    required bool fixed,
    required bool Function(String id) returnable,
  }) {
    final wire = header?.toWire() ?? const <String, Object?>{};
    final whole = wire.containsKey(OrderTypeKeys.type);
    final next = DemoOrderKind(
      type: whole ? header!.type : type,
      returnsOrderId: whole || wire.containsKey(OrderTypeKeys.returnsOrder) ? header!.returnsOrderId : returnsOrderId,
      projectId: whole || wire.containsKey(OrderTypeKeys.project) ? header!.projectId : projectId,
    );
    if ((next.type == OrderType.returnOrder) != (next.returnsOrderId != null)) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: [OrderTypeKeys.returnsOrder]);
    }
    if ((next.type == OrderType.project) != (next.projectId != null)) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: [OrderTypeKeys.project]);
    }
    if (next == this) return this;
    if (fixed) throw const OrderRefusal(OrderRefusalKind.state, missing: [OrderTypeKeys.type]);
    if (next.returnsOrderId case final id? when !returnable(id)) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: [OrderTypeKeys.returnsOrder]);
    }
    return next;
  }

  /// The kind's keys of the order's JSON, the returned order's number read by [referenceOf].
  Map<String, Object?> toJson(String? Function(String id) referenceOf) => {
    OrderTypeKeys.type: type.wire,
    OrderTypeKeys.returnsOrder: returnsOrderId,
    'returns_order_reference': switch (returnsOrderId) {
      final id? => referenceOf(id),
      null => null,
    },
    OrderTypeKeys.project: projectId,
  };

  @override
  bool operator ==(Object other) =>
      other is DemoOrderKind &&
      other.type == type &&
      other.returnsOrderId == returnsOrderId &&
      other.projectId == projectId;

  @override
  int get hashCode => Object.hash(type, returnsOrderId, projectId);
}

/// The order [o] as `customer_order_v1` answers it, read back through the same reader the real repository uses: the
/// Demo cannot drift from the shape. [currency] is the business's and [referenceOf] gives another order's number (what a
/// return order names); [goods] says whether the goods of the order all left, whether some are left past their day, and
/// what was delivered line by line; [acceptedLines] names the lines of a draft whose price the customer accepted.
CustomerOrder demoOrderView(
  DemoOrderRow o, {
  required String currency,
  required String? Function(String id) referenceOf,
  required ({bool allLeft, bool late, OrderDelivery? delivery}) goods,
  List<String> Function(DemoOrderRevision draft)? acceptedLines,
  Map<String, Object?>? Function(String customerId, List<StandaloneLine> lines)? customerCodes,
}) => CustomerOrder.fromJson({
  'order_id': o.id,
  'subject_id': o.subjectId,
  'reference': o.reference,
  'status': o.status.name,
  'origin_quote_id': o.quoteId,
  'deposit': o.deposit,
  'origin_quote_reference': o.quoteReference,
  'cancel_reason': o.cancelReason,
  'closed': switch (o.closed) {
    final c? => {'reason': c.reason, 'ordered': c.count?.ordered.toString(), 'delivered': c.count?.done.toString()},
    null => null,
  },
  ...o.kind.toJson(referenceOf),
  'has_open_change': o.status == OrderStatus.confirmed && o.revisions.any((r) => !r.confirmed),
  // #4623 SO4 -- goods left: a standing order with a goods line not marked delivered (Demo: from invoices only); a
  // return order delivers nothing
  'goods_to_deliver': o.kind.type != OrderType.returnOrder && o.status != OrderStatus.cancelled &&
      !goods.allLeft &&
      o.revisions.any((r) => r.confirmed && !r.superseded && r.lines.any((l) => l.supply == 'goods')),
  'delivery': demoOrderDeliveryJson(goods.delivery),
  // as the server reads it from the invoice, or from the collective invoice that took it
  'payment': o.paymentJson,
  // the seller's ship day, moved without a revision, and whether goods are left past their day
  'ship_confirmed_on': switch (o.shipDates[demoOrderShipKey]) {
    final day? => _demoDay(day),
    null => null,
  },
  'ship_dates_version': o.shipVersion,
  'late': goods.late,
  'invoicing': switch (o.invoice) {
    final i? => {'invoice_id': i.id, 'number': i.number},
    null => null,
  },
  'revisions': [
    for (final r in o.revisions)
      {
        'revision': r.revision,
        'status': r.confirmed ? 'confirmed' : 'draft',
        'draft_version': r.version,
        'missing': r.confirmed ? const <String>[] : demoLinesMissing(r.lines, variantsOpen: r.variantsOpen),
        'ordered_on': _demoDay(r.orderedOn),
        'requested_on': r.requestedOn == null ? null : _demoDay(r.requestedOn!),
        'buyer_reference': r.buyerReference,
        'notes': r.notes,
        'lines': r.confirmed ? r.frozen : [for (final l in r.lines) l.toDatedWire()],
        'totals': r.confirmed ? {
                'total_cents': r.totalCents,
                'currency': r.currencyOr(currency),
                'vat_totals': demoFrozenVatTotals(r.frozen),
              }
            : null,
        'currency': r.currencyOr(currency),
        'superseded': r.superseded,
        'payment_term_profile_id': r.termsProfileId,
        'header': r.header,
        'goods_abroad': r.superseded ? null : o.abroadOf?.call(r),
        'line_origins': r.origins,
        'line_dates': demoLineDates(o, r),
        'line_prices': demoLinePricesJson(r.lines),
        'line_addresses': demoLineAddressesJson(r.lines),
        ..._customerCodeKeys(r, customerCodes?.call(o.subjectId, r.lines)),
        'accepted_lines': r.confirmed ? const <String>[] : acceptedLines?.call(r) ?? const <String>[],
      },
  ],
});

/// The keys of the customer's codes on the revision [r], where [today] is what the codes say now: a draft follows them, a
/// confirmed revision keeps what it froze. Switched off, or confirmed without any, there are no such keys.
Map<String, Object?> _customerCodeKeys(DemoOrderRevision r, Map<String, Object?>? today) =>
    today == null || (r.confirmed && r.customerCodes == null)
    ? const {}
    : {
        'line_customer_code': r.confirmed ? r.customerCodes : today,
        'line_customer_code_frozen': r.confirmed,
      };

/// A day as the server writes it in the order's JSON.
String _demoDay(DateTime d) => d.toIso8601String().substring(0, 10);

/// The discount [header] leaves on the order [o] in percent, as decimal text (null: none), judged as the server judges
/// it: a text that is no discount is refused, and one above [most] too, unless [o] is confirmed with it.
String? demoOrderDiscount(DemoOrderRow o, Map<String, Object?> header, {required int most}) {
  final asked = CustomerOrderHeader(header);
  final inForce = o.revisions.where((r) => r.confirmed && !r.superseded).lastOrNull;
  final confirmed = inForce == null ? null : CustomerOrderHeader(inForce.header).discountPercent;
  return switch (orderDiscountProblem(asked.discountText, most: most, confirmed: confirmed)) {
    OrderDiscountProblem.shape => throw const OrderRefusal(
      OrderRefusalKind.incomplete,
      missing: [CustomerOrderHeader.discountKey],
    ),
    OrderDiscountProblem.aboveMost => throw OrderRefusal(
      OrderRefusalKind.discountTooHigh,
      missing: ['${CustomerOrderHeader.discountKey}:$most'],
    ),
    null => asked.discountPercent,
  };
}
