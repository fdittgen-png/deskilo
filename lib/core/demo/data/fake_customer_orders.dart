// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the in-memory sales orders the Demo and the widget tests read,
// with the server's own rules (1115): a draft has no amounts but its number
// (#4996: taken when it is created), a confirmation freezes the revision, an amendment
// is another revision, a stale version is refused, a confirmed order is
// cancelled with its reason and never deleted. #4166 -- a line of a Demo quote
// or order is frozen here as the issuer freezes it (demoFrozenLine), and
// Atelier du Marché's telephone order is seeded beside the space's orders (demo_space_orders.dart).
// #4623 -- an accepted quote becomes one order (fromQuote, [quoteOf]); a confirmed order is invoiced once, its quote
// converted ([quoteInvoiced]); its lines in force are what the Demo delivers (linesInForce).
import 'dart:convert';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../codes/dk_code.dart';
import '../../failure/app_failure.dart';
import '../../time/calendar_days.dart';
import '../demo_table.dart';
import 'demo_answered_requests.dart';
import 'demo_document_charges.dart';
import 'demo_document_dates.dart';
import 'demo_document_handover.dart';
import 'demo_line_prices.dart';
import 'demo_order_delivery.dart';
import 'demo_order_deposits.dart';
import 'demo_order_rest.dart';
import 'demo_order_supply.dart';
import 'demo_orders_domain.dart';
import 'fake_customer_order_dates.dart';
import 'fake_customer_order_rows.dart';
import 'fake_customer_order_seams.dart';
import 'fake_customer_order_story.dart';
import 'money/demo_standalone_invoice_commands.dart';
import 'money/standalone/demo_goods_abroad.dart';
import 'quotes/demo_frozen_line.dart';
import 'quotes/demo_invoice_through_money.dart';
import 'quotes/demo_quote_rules.dart' show demoLinesMissing;
import 'quotes/demo_quotes_domain.dart' show LinePriceReader, StandaloneDraft, StandaloneInvoiceCommands;

export 'fake_customer_order_rows.dart' show DemoOrderKind;
export 'fake_customer_order_seams.dart';

/// The lines of one order, as entered.
typedef DemoOrderedLines = List<StandaloneLine>;

/// #4623 SO5 -- the lines of an order's revision in force, as the Demo's deliveries read them.
typedef DemoOrderLines = DemoOrderedLines Function(String workspaceId, String orderId);

class FakeCustomerOrderRepository implements CustomerOrderRepository {
  FakeCustomerOrderRepository({
    this.mayIssue = _always,
    this.vatPercent = 20,
    this.currency = 'EUR',
    required this._clock,
    this.drawNumber,
  }) : _story = DemoOrderStory(_clock);

  /// #4996 -- the next number of the space's series (`demoDrawNumber`); unset, the repository counts its own.
  final String Function(String journal)? drawNumber;

  static bool _always() => true;

  /// Whether the signed-in person holds the right to issue invoices.
  bool Function() mayIssue;

  /// The Demo seller's one VAT rate.
  final int vatPercent;
  final String currency;
  final DateTime Function() _clock;

  /// What a customer calls the articles of its lines (`DemoCustomerCodeStore.ofLines`); null while the codes are off.
  Map<String, Object?>? Function(String customerId, List<StandaloneLine> lines)? customerCodes;

  /// Who is signed in, named by a cancellation as the server names the member who cancels; unset, it names nobody.
  DemoOrderActor? Function()? actor;

  /// Who moved each order and when, noted by every command below.
  final DemoOrderStory _story;

  final Map<String, DemoTable<DemoOrderRow>> _byWorkspace = {};
  int _next = 1;
  int _reference = 1;
  int _line = 1;

  /// An error the next call raises, once.
  Object? failNext;

  /// The calls the screens made, for tests.
  final List<String> calls = [];

  /// #4623 SO2 -- the accepted quote an order is made from, as the space's quotes read it (null: unknown or not
  /// accepted).
  DemoQuoteForOrder? Function(String workspaceId, String quoteId) quoteOf = (_, _) => null;

  /// How a customer usually pays, by its word, as the space's customers read it (null: none): a new order takes it.
  String? Function(String workspaceId, String subjectId) usualMethodOf = (_, _) => null;

  /// The space's billing customers, for an order of a customer met once: the order makes it, edits it while it is a
  /// draft never confirmed and lets it go with that draft. Unset, a one-time customer is refused as switched off.
  DemoOneTimeCustomers? oneTimeCustomers;

  /// #4623 SO3 -- told when the order of [quoteId] is invoiced: the quote is converted with the same invoice.
  void Function(String workspaceId, String quoteId, ({String id, String? number}) invoice) quoteInvoiced =
      (_, _, _) {};
  int _invoice = 950;

  /// The configured prices of the space; unset (the widget tests), nothing is configured and a price stays as sent.
  LinePriceReader? linePrices;

  /// The largest discount, in percent, the space allows on an order; the registry's default unless the Demo sets it.
  int Function() discountMost = () => orderDiscountMost(null);

  /// #4880 -- when set (the Demo always sets it), an order is invoiced through the space's own money, as every other
  /// invoice; unset, the money-less widget tests read a placeholder invoice.
  StandaloneInvoiceCommands? invoicing;

  /// The payments and deposits of the orders, through the same money; null in the widget tests without one.
  late final DemoOrderDeposits? deposits = switch (invoicing) {
    final DemoStandaloneInvoiceCommands commands => DemoOrderDeposits((
      find: _find,
      all: () => [
        for (final MapEntry(key: workspaceId, value: rows) in _byWorkspace.entries)
          for (final o in rows) (workspaceId, o),
      ],
      check: (call) => _check(call, write: true),
      currency: currency,
    ), commands),
    _ => null,
  };
  final Set<String> _delivered = {};

  /// Whether an invoice takes its order's goods out of the stock itself (deliveries are switched off); unset, never.
  bool Function()? goodsLeaveWithInvoice;

  /// What the space's deliveries took out of an order's lines; unset, nothing left yet.
  DemoDeliveredOf deliveredOf = (_, _) => const {};

  /// How much of each line the credit notes of an order's invoice took before it left. Unset, none did.
  Map<String, ExactQuantity> Function(String? invoiceId) creditedAhead = (_) => const {};

  /// Whether a customer may be delivered in parts, as the space's customers read it; unset, the default holds.
  PartialDelivery Function(String workspaceId, String subjectId) partialDeliveryOf = (_, _) => PartialDelivery.standard;

  /// How the goods of the space's documents change hands; unset (the widget tests), a header is kept as it is sent.
  DemoDocumentHandover? handover;

  /// What is said of goods that cross a border; unset (the widget tests), nothing is asked about them.
  DemoGoodsAbroad? abroad;

  /// The answer for the goods of [rev] of [o]; null for a return, which is never invoiced.
  Map<String, Object?>? _abroadOf(DemoOrderRow o, DemoOrderRevision rev) =>
      o.kind.type == OrderType.returnOrder ? null : abroad?.answer(_spaceOf(o), _goodsOf(o, rev));

  static DemoGoodsRevision _goodsOf(DemoOrderRow o, DemoOrderRevision rev) =>
      (subjectId: o.subjectId, header: rev.header, lines: rev.lines, quoteId: o.quoteId, orderId: o.id);

  /// The order [id] of any space as the answer reads it: its last revision, or with [inForce] the confirmed one.
  DemoGoodsRevision? goodsById(String id, {required bool inForce}) {
    for (final orders in _byWorkspace.values) {
      final o = orders.byId(id);
      if (o == null) continue;
      final rev = o.revisions.where((r) => !inForce || (r.confirmed && !r.superseded)).lastOrNull;
      return rev == null ? null : _goodsOf(o, rev);
    }
    return null;
  }

  /// The delivery charges of the space's documents; unset (the widget tests), a charge is kept as it is sent.
  DemoDocumentCharges? charges;

  /// How the goods of an accepted quote change hands and which charges it does without, which its order takes over; unset,
  /// the quote says nothing of it.
  Map<String, Object?> Function(String workspaceId, String quoteId) handoverOfQuote = (_, _) => const {};

  /// The header a save of [o] leaves on [rev]: what was sent ([sent]) merged key by key, a new order's defaults under it,
  /// and the addresses it keeps. With [partyTyped] the customer's own address was typed with the order: the copy of it is
  /// taken again.
  Map<String, Object?> _headerOf(
    String workspaceId,
    DemoOrderRow o,
    DemoOrderRevision rev,
    CustomerOrderHeader? sent, {
    required bool isNew,
    required bool partyTyped,
  }) {
    final header = sent?.toWire() ?? const <String, Object?>{};
    final wire = demoHandoverSent(
      handover?.vatIdChecked(workspaceId, o.subjectId, header, refuse: _refuseHandover) ?? header,
    );
    final own = switch (rev.header[DocumentHandover.addressesKey]) {
      {'delivery': {'source': 'customer'}} => true,
      _ => false,
    };
    final merged = {
      ...rev.header,
      if (partyTyped && own) DocumentHandover.addressesKey: const {'delivery': {'source': 'customer'}},
      if (isNew) ...?handover?.defaults(sent?.type ?? OrderType.sales),
      ...wire,
    };
    return handover?.stored(workspaceId, o.subjectId, merged, refuse: _refuseHandover) ?? merged;
  }

  /// The lines a save of [o] keeps of the [priced] ones, its delivery charges made anew: goods that come back bring none.
  Future<List<StandaloneLine>> _charged(
    DemoOrderRow o,
    DemoChargedDocument document,
    List<StandaloneLine> priced,
  ) async {
    final rules = charges;
    if (rules == null || o.kind.type == OrderType.returnOrder) return priced;
    final refused = rules.refused(document, priced);
    if (refused.isNotEmpty) throw OrderRefusal(OrderRefusalKind.incomplete, missing: refused);
    return _withIds(await rules.kept(document, priced, currency: currency));
  }

  /// The refusal of a header that says what it may not of the handover.
  static Never _refuseHandover(String fact) => throw OrderRefusal(OrderRefusalKind.incomplete, missing: [fact]);

  /// Whether no goods of [o] are left to deliver: all were delivered, or they left with its invoice.
  bool _settled(DemoOrderRow o) =>
      _delivered.contains(o.id) || (o.invoice != null && (goodsLeaveWithInvoice?.call() ?? false));

  /// What [o] delivered and what is left; none while the space delivers no goods.
  OrderDelivery? _delivery(DemoOrderRow o) => (goodsLeaveWithInvoice?.call() ?? false)
      ? null
      : demoOrderDelivery(
          o,
          taken: deliveredOf(o.id, o.invoice?.id),
          credited: creditedAhead(o.invoice?.id),
          settled: _settled(o),
          customer: partialDeliveryOf(_spaceOf(o), o.subjectId),
        );

  /// Whether the goods of [o] all left, whether some are left past their day, and what was delivered line by line.
  ({bool allLeft, bool late, OrderDelivery? delivery}) _goods(DemoOrderRow o) {
    final delivery = _delivery(o);
    final allLeft = _settled(o) || delivery?.state == OrderDeliveryState.complete;
    // where nothing says what was delivered, every line is left until all goods are gone
    bool left(String? lineId) => !allLeft && !(delivery?.lines.any((l) => l.lineId == lineId && l.left.isZero) ?? false);
    return (allLeft: allLeft, late: demoOrderLate(o, today: _today, left: left), delivery: delivery);
  }

  /// What the order [orderId] delivered and what is left: what its next delivery is held to.
  OrderDelivery? deliveryOf(String workspaceId, String orderId) =>
      switch (_of(workspaceId).where((o) => o.id == orderId).firstOrNull) {
        final o? => _delivery(o),
        null => null,
      };

  /// What the goods of an order lack, from the business's own stock; unset, the business keeps none.
  DemoSupplyOf? supplyOf;

  @override
  Future<OrderSupply?> supply(String workspaceId, String orderId) async {
    _check('supply');
    // an order of another business is refused as the server refuses it
    final o = _of(workspaceId).byId(orderId) ?? (throw const OrderRefusal(OrderRefusalKind.notAllowed));
    final needs = _needsOf(o);
    return needs.isEmpty ? null : supplyOf?.call(o.id, needs, promised: o.status != OrderStatus.draft);
  }

  /// The goods lines of the order [orderId] with what is left to deliver of each, as [supply] asks for them.
  List<DemoGoodsNeed> goodsNeeds(String workspaceId, String orderId) => switch (_of(workspaceId).byId(orderId)) {
    final o? => _needsOf(o),
    null => const [],
  };

  /// The goods lines of [o] with what is left to deliver of each: of the draft while it was never confirmed, else of
  /// the revision in force; none of a return and of an order that was cancelled or closed.
  List<DemoGoodsNeed> _needsOf(DemoOrderRow o) {
    if (o.status == OrderStatus.cancelled || o.closed != null || o.kind.type == OrderType.returnOrder) return const [];
    final draft = o.status == OrderStatus.draft;
    final revision = draft ? o.revisions.last : o.revisions.lastWhere((r) => r.confirmed && !r.superseded);
    final left = {for (final l in _delivery(o)?.lines ?? const <OrderDeliveryLine>[]) l.lineId: l.left};
    return [
      for (final l in revision.lines)
        // a line of a draft may still wait for its quantity
        if (l.supply == 'goods')
          if (ExactQuantity.tryParse(l.quantity).value case final ordered?)
            (
              lineId: l.lineId ?? '',
              itemId: l.itemId,
              variantId: l.variantId,
              unit: l.unitCode,
              left: !draft && _settled(o) ? ExactQuantity.zero : left[l.lineId] ?? ordered,
              wantedOn: l.requestedOn ?? revision.requestedOn,
            ),
    ];
  }

  @override
  Future<List<OrderBacklogLine>> backlog(String workspaceId) async {
    _check('backlog');
    return demoOrderBacklog([for (final o in _of(workspaceId)) (order: o, delivery: _delivery(o))]);
  }

  /// The orders of [workspaceId] whose goods may still be owed: confirmed or invoiced, not a return, not settled.
  Iterable<DemoOrderRow> owing(String workspaceId) => _of(workspaceId).where(
    (o) =>
        const {OrderStatus.confirmed, OrderStatus.invoiced}.contains(o.status) &&
        o.kind.type != OrderType.returnOrder &&
        !_settled(o),
  );

  /// Marks the goods of [orderId] as all delivered.
  void markDelivered(String orderId) {
    _delivered.add(orderId);
    _story.note(orderId, OrderEventKind.delivered);
  }

  /// Told when the business [workspaceId] said a ship day, delivered, or took goods back: a linked customer reads it. Unset,
  /// nobody is told.
  Future<void> Function(String workspaceId)? onShipped;

  /// What the order [orderId] ships, as a linked customer is told it: its lines in force, the day the order ships and the day
  /// of each line by its id, none once it was cancelled, and the invoice it became. Null for a draft and for no order.
  ({List<StandaloneLine> lines, DateTime? day, Map<String, DateTime> days, String? invoiceId})? shippingOf(
    String workspaceId,
    String orderId,
  ) {
    final o = _of(workspaceId).byId(orderId);
    final inForce = o?.revisions.where((r) => r.confirmed && !r.superseded).lastOrNull;
    if (o == null || inForce == null) return null;
    final days = o.status == OrderStatus.cancelled ? const <String, DateTime>{} : o.shipDates;
    return (
      lines: inForce.lines,
      day: days[demoOrderShipKey],
      days: {
        for (final MapEntry(:key, :value) in days.entries)
          if (key != demoOrderShipKey) key: value,
      },
      invoiceId: o.invoice?.id,
    );
  }

  /// The order of [workspaceId] that became the invoice [invoiceId]; null when none did.
  String? orderInvoicedAs(String workspaceId, String invoiceId) =>
      _of(workspaceId).where((o) => o.invoice?.id == invoiceId).firstOrNull?.id;

  /// Notes in the history of the order [orderId] that the delivery [id] was made [at].
  void noteDelivered(String orderId, String id, DateTime at) =>
      _story.noteDelivery(orderId, OrderEventKind.delivered, id, at: at);

  /// Who delivers the order [id], or the order invoiced as [id], asks how its goods change hands and where each line goes,
  /// as its revision in force says; null when there is no such order.
  ({DocumentHandover handover, Map<String, HandoverAddress> to})? destinationsOf(String workspaceId, String id) {
    final o = _of(workspaceId).where((o) => o.id == id || o.invoice?.id == id).firstOrNull;
    final inForce = o?.revisions.where((r) => r.confirmed && !r.superseded).lastOrNull;
    if (inForce == null) return null;
    final handover = DocumentHandover.of(inForce.header);
    return (handover: handover, to: lineDestinations(handover, inForce.lines));
  }

  /// Notes in the history of the order [orderId] that somebody said who carries the delivery [id].
  void noteTracked(String orderId, String id) =>
      _story.noteDelivery(orderId, OrderEventKind.tracked, id);

  /// When [orderId] was first confirmed; null while it is a draft, and for an order the Demo does not hold.
  DateTime? confirmedSince(String workspaceId, String orderId) =>
      switch (_of(workspaceId).byId(orderId)?.revisions.where((r) => r.confirmed).firstOrNull) {
        final rev? => rev.confirmedAt ?? rev.orderedOn,
        null => null,
      };

  /// #4623 SO5 -- the lines of [orderId]'s revision in force, as entered (their item and unit): what the Demo delivers.
  List<StandaloneLine> linesInForce(String workspaceId, String orderId) =>
      _find(workspaceId, orderId).revisions.lastWhere((r) => r.confirmed && !r.superseded).lines;

  /// The order made from [quoteId], as the quote names it: its id, its number and its state.
  DemoOrderOfQuote? orderOfQuote(String workspaceId, String quoteId) {
    final o = _of(workspaceId).where((o) => o.quoteId == quoteId).firstOrNull;
    return o == null ? null : (id: o.id, reference: o.reference, status: o.status.name);
  }

  /// The number of the order [id], whichever space holds it: what a return order names.
  String? _referenceOf(String id) {
    for (final table in _byWorkspace.values) {
      if (table.byId(id) case final o?) return o.reference;
    }
    return null;
  }

  /// The customers of the orders of [workspaceId], one for each order.
  Iterable<String> customersOf(String workspaceId) => _of(workspaceId).map((order) => order.subjectId);

  /// The drafts of [subjectId], by id: what goes with them when two records are joined.
  List<String> draftsOf(String workspaceId, String subjectId) => [
    for (final o in _of(workspaceId))
      if (o.subjectId == subjectId && o.status == OrderStatus.draft) o.id,
  ];

  /// Writes the draft [id] for the customer [subjectId].
  void moveDraft(String workspaceId, String id, String subjectId) => _of(workspaceId).byId(id)?.subjectId = subjectId;

  /// How the order [id] stands: its state and what it says.
  String draftStands(String workspaceId, String id) {
    final o = _of(workspaceId).byId(id);
    return o == null ? '' : '${o.status.name} ${o.reference} ${o.revisions.length}';
  }

  /// Whether an order of [subjectId] is confirmed and not finished; a draft is not running yet.
  bool running(String workspaceId, String subjectId) =>
      _of(workspaceId).any((o) => o.subjectId == subjectId && o.status == OrderStatus.confirmed);

  /// Whom the order [id] of [workspaceId] is for; null for an order it does not hold.
  String? customerOf(String workspaceId, String id) => _of(workspaceId).byId(id)?.subjectId;

  /// The order of [workspaceId] that has the line [lineId], by its id and its number: how a seed finds one it laid down.
  ({String id, String number}) seededWithLine(String workspaceId, String lineId) {
    final o = _of(workspaceId).firstWhere((o) => o.revisions.any((r) => r.lines.any((l) => l.lineId == lineId)));
    return (id: o.id, number: o.reference ?? '');
  }

  DemoTable<DemoOrderRow> _of(String workspaceId) =>
      _byWorkspace.putIfAbsent(workspaceId, () => DemoTable<DemoOrderRow>((o) => o.id));

  void _check(String call, {bool write = false}) {
    calls.add(call);
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    if (write && !mayIssue()) throw const OrderRefusal(OrderRefusalKind.notAllowed);
  }

  DemoOrderRow _find(String workspaceId, String id) =>
      _of(workspaceId).byId(id) ?? (throw const OrderRefusal(OrderRefusalKind.state));

  DateTime get _today {
    final now = _clock();
    return DateTime(now.year, now.month, now.day);
  }

  /// Seeds a draft (never confirmed) for [subjectId].
  void seedDraft(
    String workspaceId, {
    required String subjectId,
    required List<StandaloneLine> lines,
    required DateTime orderedOn,
  }) {
    final o = DemoOrderRow('order-${_next++}', subjectId)
      ..reference = _newReference(orderedOn)
      ..revisions.add(DemoOrderRevision(1, orderedOn, _withIds(lines)));
    _of(workspaceId).add(o);
    _story.note(o.id, OrderEventKind.created, revision: 1);
  }

  /// Seeds the draft an order of another server became here, and answers its id and its lines with their identities.
  ({String id, List<StandaloneLine> lines}) seedAsked(
    String workspaceId, {
    required String subjectId,
    required List<StandaloneLine> lines,
    required DateTime orderedOn,
  }) {
    seedDraft(workspaceId, subjectId: subjectId, lines: lines, orderedOn: orderedOn);
    final o = _of(workspaceId).last;
    return (id: o.id, lines: o.revisions.last.lines);
  }

  /// Writes the item and the variant chosen for the line [lineId] into the draft [orderId], or takes them out of it.
  void chooseItem(String workspaceId, String orderId, String lineId, {String? itemId, String? variantId}) {
    final rev = _find(workspaceId, orderId).revisions.last;
    rev.lines = [
      for (final l in rev.lines)
        if (l.lineId == lineId) l.withGoods((itemId: itemId, tags: const [])).withVariant(variantId) else l,
    ];
  }

  /// The last order of [workspaceId], seeded as a draft and then delivered to the customer's default delivery address, as
  /// [rules] take it, with [charge] after its lines.
  void seedChargedLast(String workspaceId, DemoDocumentHandover rules, StandaloneLine charge) {
    final o = _of(workspaceId).last;
    o.revisions.last
      ..header = rules.stored(
        workspaceId,
        o.subjectId,
        {DocumentHandover.modeKey: DeliveryMode.delivered.wire},
        refuse: _refuseHandover,
      )
      ..lines = [...o.revisions.last.lines, ..._withIds([charge])];
  }

  /// Seeds a confirmed order (revision 1) for [subjectId], taken on [orderedOn], with the day it is wanted by, the
  /// customer's reference and the notes in [extras].
  void seedConfirmed(
    String workspaceId, {
    required String subjectId,
    required List<StandaloneLine> lines,
    required DateTime orderedOn,
    ({DateTime? requestedOn, String buyerReference, String notes}) extras = (
      requestedOn: null,
      buyerReference: '',
      notes: '',
    ),
    DemoOrderKind kind = const DemoOrderKind(),
  }) {
    final rev = DemoOrderRevision(1, orderedOn, _withIds(lines))
      ..requestedOn = extras.requestedOn
      ..buyerReference = extras.buyerReference
      ..notes = extras.notes;
    // confirmed as the server confirms: with what the customer calls the articles
    _freeze(rev..customerCodes = customerCodes?.call(subjectId, rev.lines));
    final o = DemoOrderRow('order-${_next++}', subjectId)
      ..revisions.add(rev)
      ..reference = _newReference(orderedOn)
      ..status = OrderStatus.confirmed
      ..kind = kind;
    _of(workspaceId).add(o);
    _story..note(o.id, OrderEventKind.created, revision: 1)..note(o.id, OrderEventKind.confirmed, revision: 1);
  }

  /// The last order of [workspaceId], seeded confirmed: its history says it was made and confirmed [at] a moment.
  void seedConfirmedAtLast(String workspaceId, DateTime at) => _story.datedBack(_of(workspaceId).last.id, at);

  /// The last order of [workspaceId], seeded confirmed and then changed: its next revision, confirmed at [confirmedAt], has
  /// [lines] and is wanted by [requestedOn].
  void seedAmendedLast(
    String workspaceId, {
    required List<StandaloneLine> lines,
    required DateTime? requestedOn,
    required DateTime confirmedAt,
  }) {
    final o = _of(workspaceId).last;
    final before = o.revisions.last..superseded = true;
    final rev = DemoOrderRevision(before.revision + 1, before.orderedOn, _withIds(lines))
      ..requestedOn = requestedOn
      ..buyerReference = before.buyerReference
      ..notes = before.notes
      ..header = {...before.header}
      ..confirmedAt = confirmedAt;
    _freeze(rev..customerCodes = customerCodes?.call(o.subjectId, rev.lines), o);
    o.revisions.add(rev);
    _story
      ..note(o.id, OrderEventKind.amended, revision: rev.revision)
      ..note(o.id, OrderEventKind.confirmed, revision: rev.revision);
  }

  /// The last order of [workspaceId], seeded and then delivered to the customer's default delivery address: its revision
  /// is frozen again with the copy of it, as [rules] take it, and with the [sender] of the goods where one is said.
  void seedDeliveredLast(String workspaceId, DemoDocumentHandover rules, {GoodsSender? sender}) {
    final o = _of(workspaceId).last;
    final rev = o.revisions.last;
    final header = {
      ...rev.header,
      DocumentHandover.modeKey: DeliveryMode.delivered.wire,
      if (sender != null) DocumentHandover.wayKey: {'sender': sender.wire},
    };
    rev.header = rules.stored(workspaceId, o.subjectId, header, refuse: _refuseHandover);
    rev.lines = rules.linesStored(
      (workspaceId: workspaceId, subjectId: o.subjectId, header: rev.header),
      rev.lines,
      before: const [],
      refuse: _refuseHandover,
    );
    _freeze(rev, o);
  }

  /// The last order of [workspaceId], seeded and then stated in [currency]: its revision is frozen again in it, as
  /// the server freezes a revision in the currency its header states.
  void seedCurrencyLast(String workspaceId, String currency) {
    final rev = _of(workspaceId).last.revisions.last;
    _freeze(rev..header = {...rev.header, 'currency': currency});
  }

  /// The last order of [workspaceId], seeded confirmed and then invoiced as [number], with [paidMinor] of its invoice
  /// paid, [creditedMinor] of it credited, [givenUpMinor] of it given up, or the invoice cancelled ([voided]): what the order's payment reads, as the
  /// server reads it from the invoice.
  void seedInvoicedLast(
    String workspaceId,
    String number, {
    int paidMinor = 0,
    int creditedMinor = 0,
    int givenUpMinor = 0,
    bool voided = false,
  }) {
    _of(workspaceId).last
      ..invoice = (id: 'invoice-$number', number: number)
      ..status = OrderStatus.invoiced
      ..paidMinor = paidMinor
      ..creditedMinor = creditedMinor
      ..givenUpMinor = givenUpMinor
      ..invoiceVoided = voided;
  }

  /// The last order of [workspaceId], invoiced, with [payment] as the whole answer of the server about its payment: for what the
  /// figures of [seedInvoicedLast] cannot say, an invoice in a collective one.
  void seedPaymentLast(String workspaceId, Map<String, Object?> payment) => _of(workspaceId).last.invoiced = payment;

  /// The last order of [workspaceId], seeded and then agreed to be paid by the method of this [wireName].
  void seedMethodLast(String workspaceId, String wireName) {
    final rev = _of(workspaceId).last.revisions.last;
    rev.header = {...rev.header, CustomerOrderHeader.paymentMethodKey: wireName};
  }

  /// What was recorded from [orderId] before its invoice, in order.
  List<OrderPaymentInput> paymentsRecorded(String workspaceId, String orderId) => [
    for (final a in _find(workspaceId, orderId).advances) a.input,
  ];

  /// The last order of [workspaceId], seeded, and what it comes to.
  ({String id, int totalCents}) lastSeeded(String workspaceId) {
    final o = _of(workspaceId).last;
    return (id: o.id, totalCents: o.revisions.last.totalCents);
  }

  /// The last order of [workspaceId], seeded, with [input] received in advance: a credit of its customer when
  /// [confirmed], else awaiting its confirmation.
  void seedAdvanceLast(String workspaceId, OrderPaymentInput input, {bool confirmed = true}) {
    final o = _of(workspaceId).last;
    final id = 'advance-${o.id}-${o.advances.length + 1}';
    o.advances.add(
      DemoOrderAdvance(
        paymentId: id,
        requestId: id,
        input: input,
        confirmed: confirmed,
      ),
    );
  }

  /// The last order of [workspaceId], seeded and then promised to ship on [day]: the order's own ship day, which every
  /// line takes, as the server writes it.
  void seedShipDayLast(String workspaceId, DateTime day) {
    final o = _of(workspaceId).last;
    demoSetShipDates(o, expectedVersion: o.shipVersion, input: OrderShipDatesInput(orderDay: day));
  }

  /// The last order of [workspaceId], seeded and then cancelled with [reason].
  void seedCancelLast(String workspaceId, String reason) => _cancel(_of(workspaceId).last, reason);

  String _newReference(DateTime on) =>
      drawNumber?.call('order') ?? 'ORD-${on.year}-${(_reference++).toString().padLeft(4, '0')}';

  /// Fixes the lines and the total of [rev] as confirmed. With its order [o] the goods sent to another country count without VAT
  /// where every fact is there, as the server counts them.
  void _freeze(DemoOrderRevision rev, [DemoOrderRow? o]) {
    final goods = o == null ? null : _abroadOf(o, rev);
    rev
      ..confirmed = true
      ..frozen = [
        for (final l in rev.lines)
          demoFrozenLine(
            l,
            vatPercent: vatPercent,
            currency: rev.currencyOr(currency),
            category: DemoGoodsAbroad.categoryOf(goods, l, rev.lines, '') ?? '',
          ),
      ]
      ..totalCents = demoFrozenTotal(rev.frozen);
  }

  /// The lines in force of the confirmed order made from [quoteId], as typed and as frozen: what a deposit on the quote
  /// is a share of. Null without such an order.
  ({List<StandaloneLine> lines, List<Map<String, Object?>> frozen})? inForceOfQuote(
    String workspaceId,
    String quoteId,
  ) {
    final o = _of(workspaceId).where((o) => o.quoteId == quoteId && o.status == OrderStatus.confirmed).firstOrNull;
    final rev = o?.revisions.where((r) => r.confirmed && !r.superseded).lastOrNull;
    return rev == null ? null : (lines: rev.lines, frozen: rev.frozen);
  }

  /// What the deposit of a quote says, as the quotes of the space know it; unset, no order has one.
  Map<String, Object?>? Function(String? quoteId) depositOf = (_) => null;

  /// The order as `customer_order_v1` answers it (demoOrderView), with what this repository knows of it.
  CustomerOrder _view(DemoOrderRow o) => demoOrderView(
    o
      ..deposit = depositOf(o.quoteId)
      ..abroadOf = ((r) => _abroadOf(o, r))
      ..prepaid = deposits?.json(_spaceOf(o), o)
      ..invoiced = deposits == null ? o.invoiced : deposits!.invoiceJson(o),
    currency: currency,
    referenceOf: _referenceOf,
    goods: _goods(o),
    // the order names no space of its own: a line's quote and the order returned are read in the space that holds it
    acceptedLines: (r) => demoAcceptedLines(
      r.lines,
      _priced(_spaceOf(o), o, r, discount: CustomerOrderHeader(r.header).discountPercent),
    ),
    customerCodes: customerCodes,
  );

  @override
  Future<SalesListPage<CustomerOrderRow>> ordersPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) async {
    pagesAsked.add((query: query, after: after, limit: limit));
    return orderPageOf((await orders(workspaceId)).orders, query, after: after, limit: limit, known: known);
  }

  /// The questions the list asked, in their order.
  final List<({SalesListQuery query, Map<String, Object?>? after, int limit})> pagesAsked = [];

  @override
  Future<CustomerOrderList> orders(
    String workspaceId, {
    OrderStatus? status,
    OrderType? type,
    bool late = false,
  }) async {
    _check('orders');
    final all = _of(workspaceId).reversed.where((o) => type == null || o.kind.type == type);
    final shown = [for (final o in all) if (status == null || o.status == status) _view(o)];
    return CustomerOrderList(
      orders: [for (final o in shown) if (!late || o.ship.late) o],
      counts: OrderCounts.tally([for (final o in all) o.status]),
    );
  }

  @override
  Future<OrderHistoryPage> history(
    String workspaceId,
    String orderId, {
    int limit = orderHistoryPageSize,
    Map<String, Object?>? before,
  }) async {
    _check('history');
    return OrderHistoryPage.fromJson(_story.page(_find(workspaceId, orderId).id, limit: limit, before: before));
  }

  @override
  Future<CustomerOrder> orderById(String workspaceId, String orderId) async {
    _check('order');
    return _view(_find(workspaceId, orderId));
  }

  List<StandaloneLine> _withIds(List<StandaloneLine> lines) => [
    for (final l in lines)
      if (l.lineId == null) l.withLineId('order-line-${_line++}') else l,
  ];

  @override
  Future<OrderSaved> saveDraft(
    String workspaceId, {
    required OrderDraftInput input,
    String? orderId,
    int? expectedVersion,
  }) async {
    _check('saveDraft', write: true);
    final request = orderId == null ? input.requestId : null;
    final content = (workspaceId, jsonEncode(input.toWire()));
    if (request != null) {
      if (_madeBy.answerTo(request, content) case final had?) return had;
    }
    final saved = await _saveDraft(workspaceId, input, orderId: orderId, expectedVersion: expectedVersion);
    return request == null ? saved : _madeBy.keep(request, content, saved);
  }

  /// The new orders, by the request that made each.
  final _madeBy = DemoAnsweredRequests<OrderSaved>();

  Future<OrderSaved> _saveDraft(
    String workspaceId,
    OrderDraftInput input, {
    String? orderId,
    int? expectedVersion,
  }) async {
    final on = input.orderedOn ?? _today;
    final wanted = input.requestedOn;
    _checkRequestedOn(on, wanted);
    final party = input.oneTimeParty;
    final made = await _oneTimeSubject(workspaceId, input, orderId);
    // as the server: the request that already made its order answers that order
    if (made.order case final had?) {
      final last = had.revisions.last;
      return OrderSaved(orderId: had.id, revision: last.revision, version: last.version);
    }
    final subject = made.subject ?? (throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['subject']));
    final o = orderId == null
        ? (DemoOrderRow('order-${_next++}', subject)
            ..reference = _newReference(on)
            ..revisions.add(DemoOrderRevision(1, on, const [])))
        : _find(workspaceId, orderId);
    if (o.subjectId != subject) throw const OrderRefusal(OrderRefusalKind.state);
    final rev = o.revisions.last;
    if (rev.confirmed) throw const OrderRefusal(OrderRefusalKind.state);
    if (orderId != null && expectedVersion != rev.version) throw const OrderRefusal(OrderRefusalKind.stale);
    if (orderId != null && party != null) await _editOneTime(workspaceId, o, party);
    // as the server: a new order takes its customer's usual method unless its first save names one, or none
    if (orderId == null) {
      rev.takeUsualMethod(usualMethodOf(workspaceId, o.subjectId), named: input.header?.statesPaymentMethod ?? false);
    }
    // as the server: a header sent is merged key by key, and the discount it leaves is judged before anything
    // is written
    final header = _headerOf(workspaceId, o, rev, input.header, isNew: orderId == null, partyTyped: party != null);
    final discount = demoOrderDiscount(o, header, most: discountMost());
    // as the server: each line keeps the address it had unless another is chosen for it
    final entered = _withIds(input.lines);
    final addressed =
        handover?.linesStored((workspaceId: workspaceId, subjectId: o.subjectId, header: header), entered,
            before: rev.lines, refuse: _refuseHandover, partyTyped: party != null) ??
        entered;
    // as the server: the kind is the order's own, a return order naming a confirmed or invoiced order of its customer
    o.kind = o.kind.after(input.header, fixed: o.revisions.any((r) => r.confirmed), returnable: (id) => switch (
        _of(workspaceId).byId(id)) {
      final src? => src.subjectId == o.subjectId && src.kind.type != OrderType.returnOrder &&
          (src.status == OrderStatus.confirmed || src.status == OrderStatus.invoiced),
      null => false,
    });
    // as the server: the order's day wanted replaces its lines' days, and each line takes its configured price
    final priced = await demoLinesPriced(
      linePrices,
      sent: demoLinesDated(addressed, wanted, on),
      stored: rev.lines,
      document: _priced(workspaceId, o, rev, on: on, currency: input.header?.currency, discount: discount),
    );
    final variantsOpen = await demoVariantsOpen(linePrices, workspaceId, priced);
    final document = (workspaceId: workspaceId, subjectId: o.subjectId, header: header, stored: rev.lines);
    final lines = await _charged(o, document, priced);
    rev
      ..orderedOn = on
      ..requestedOn = wanted
      ..buyerReference = input.buyerReference
      ..notes = input.notes
      ..lines = lines
      ..variantsOpen = variantsOpen
      // as the server: a line keeps the quote line it came from by its identity
      ..keepOrigins();
    if (input.terms case final terms?) rev.termsProfileId = terms.profileId;
    // as the server: a header sent is merged key by key, a key sent as null is removed, none sent keeps the stored one
    rev.header = header
      ..removeWhere((k, v) => v == null || k == OrderTypeKeys.type || k == OrderTypeKeys.returnsOrder ||
          k == OrderTypeKeys.project);
    if (orderId == null) {
      _of(workspaceId).add(o);
      _story.note(o.id, OrderEventKind.created, revision: 1);
    } else {
      rev.version++;
    }
    final missing = demoLinesMissing(rev.lines, variantsOpen: rev.variantsOpen);
    return OrderSaved(orderId: o.id, revision: rev.revision, version: rev.version, missing: missing);
  }

  /// What the lines of revision [rev] of [o] are priced for, on [on] in [currency] (null: the one it states). The
  /// customer accepted a line made from a quote at the quote's price, a return takes a line back at its order's, and an
  /// amendment keeps the prices of the revision in force. [discount] is the one the save leaves on the order.
  DemoPricedDocument _priced(
    String workspaceId,
    DemoOrderRow o,
    DemoOrderRevision rev, {
    DateTime? on,
    String? currency,
    required String? discount,
  }) => (
    workspaceId: workspaceId,
    memberId: o.subjectId,
    on: on ?? rev.orderedOn,
    currency: currency ?? rev.header['currency'] as String?,
    acceptedOf: (line) => switch ((rev.origins[line.lineId], o.kind.returnsOrderId)) {
      (final origin?, _) =>
        quoteOf(workspaceId, '${origin['id']}')?.lines.where((q) => q.lineId == origin['line_id']).firstOrNull,
      (null, final returned?) => linesInForce(workspaceId, returned).where((l) => l.lineId == line.lineId).firstOrNull,
      _ => null,
    },
    inForce: o.revisions.where((r) => r.confirmed && !r.superseded).lastOrNull?.lines ?? const [],
    discount: discount,
    discountWas: CustomerOrderHeader(rev.header).discountPercent,
  );

  /// The space that holds the order [o].
  String _spaceOf(DemoOrderRow o) =>
      _byWorkspace.entries.firstWhere((e) => e.value.byId(o.id) != null).key;

  /// Refuses a requested date before the order's day or past the longest wait after it, as the server does.
  static void _checkRequestedOn(DateTime on, DateTime? wanted) {
    if (wanted != null && (wanted.isBefore(on) || wanted.isAfter(addCalendarDays(on, orderLongestWaitDays)))) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['requested_on']);
    }
  }

  /// Edits the party of [o]'s one-time customer, as the server does for a draft never confirmed; from the first
  /// confirmation, or for a customer of the list, the edit is refused.
  Future<void> _editOneTime(String workspaceId, DemoOrderRow o, BillingPartyDraft party) async {
    final port = oneTimeCustomers!;
    if (o.status != OrderStatus.draft || !port.isOneTime(workspaceId, o.subjectId)) {
      throw const OrderRefusal(OrderRefusalKind.state, missing: ['one_time_customer']);
    }
    await port.editOneTime(workspaceId, o.subjectId, party);
  }

  /// Told when an order was confirmed, closed or cancelled, with the reason: the business it is shared with hears of it.
  Future<void> Function(String workspaceId, String orderId, String reason)? onChanged;

  @override
  Future<OrderConfirmed> confirm(
    String workspaceId,
    String orderId, {
    required int revision,
    required int version,
  }) async {
    _check('confirm', write: true);
    final o = _find(workspaceId, orderId);
    final rev = o.revisions.where((r) => r.revision == revision).firstOrNull;
    if (rev == null) throw const OrderRefusal(OrderRefusalKind.state);
    if (rev.confirmed) {
      return OrderConfirmed(orderId: o.id, reference: o.reference ?? '', revision: revision, replayed: true);
    }
    if (o.status != OrderStatus.draft && o.status != OrderStatus.confirmed) {
      throw const OrderRefusal(OrderRefusalKind.state);
    }
    if (rev.version != version) throw const OrderRefusal(OrderRefusalKind.stale);
    final missing = [
      ...DemoGoodsAbroad.missing(_abroadOf(o, rev)),
      ...demoLinesMissing(rev.lines, variantsOpen: rev.variantsOpen),
    ];
    if (missing.isNotEmpty) throw OrderRefusal(OrderRefusalKind.incomplete, missing: missing);
    // as the server: a configured price that moved since the draft was saved is seen before it is binding
    final discount = demoOrderDiscount(o, rev.header, most: discountMost());
    final moved = await demoPricesMoved(
      linePrices,
      rev.lines,
      document: _priced(workspaceId, o, rev, discount: discount),
    );
    if (moved.isNotEmpty) throw OrderRefusal(OrderRefusalKind.pricesChanged, missing: moved);
    // as the server: goods to deliver need an address while the space delivers goods
    if (o.kind.type != OrderType.returnOrder &&
        (handover?.goodsDelivered() ?? false) &&
        demoDeliveryAddressMissing(rev.header, rev.lines)) {
      throw const OrderRefusal(OrderRefusalKind.addressMissing, missing: [DocumentHandover.addressFact]);
    }
    // as the server: an amendment is not confirmed below the deposits that stand
    if (o.status == OrderStatus.confirmed) {
      final dry = DemoOrderRevision(rev.revision, rev.orderedOn, rev.lines)..header = rev.header;
      _freeze(dry, o);
      final over = (deposits?.standingMinor(o) ?? 0) - dry.totalCents;
      if (over > 0) throw OrderRefusal(OrderRefusalKind.belowDeposits, missing: ['$over']);
    }
    for (final earlier in o.revisions.where((r) => r.confirmed)) {
      earlier.superseded = true;
    }
    _freeze(rev
      ..confirmedAt = _clock()
      ..customerCodes = customerCodes?.call(o.subjectId, rev.lines), o);
    // as the server: the ship days of lines the confirmed revision no longer has are gone
    demoDropRemovedShipDates(o, rev);
    o
      ..reference ??= _newReference(rev.orderedOn)
      ..status = OrderStatus.confirmed;
    _story.note(o.id, OrderEventKind.confirmed, revision: revision);
    await onChanged?.call(workspaceId, orderId, '');
    return OrderConfirmed(orderId: o.id, reference: o.reference!, revision: revision, replayed: false);
  }

  @override
  Future<OrderSaved> amend(String workspaceId, String orderId) async {
    _check('amend', write: true);
    final o = _find(workspaceId, orderId);
    if (o.closed != null) throw const OrderRefusal(OrderRefusalKind.restKept, missing: [RestRefusalWords.closed]);
    if (o.status != OrderStatus.confirmed || !o.revisions.last.confirmed) {
      throw const OrderRefusal(OrderRefusalKind.state);
    }
    final last = o.revisions.last;
    final next = DemoOrderRevision(last.revision + 1, last.orderedOn, last.lines)
      ..requestedOn = last.requestedOn
      ..buyerReference = last.buyerReference
      ..notes = last.notes
      ..termsProfileId = last.termsProfileId
      ..header = {...last.header}
      ..origins = {...last.origins};
    o.revisions.add(next);
    _story.note(o.id, OrderEventKind.amended, revision: next.revision);
    return OrderSaved(orderId: o.id, revision: next.revision, version: next.version);
  }

  @override
  Future<OrderRestPreview> previewRest(String workspaceId, String orderId, {required int revision}) async {
    _check('previewRest', write: true);
    final o = _find(workspaceId, orderId);
    return demoPreviewRest(o, _delivery(o), revision: revision, currency: currency, freeze: (r) => _freeze(r, o));
  }

  /// Closes the rest as the server does: a last confirmed revision holds what was delivered.
  @override
  Future<void> closeRest(
    String workspaceId,
    String orderId, {
    required int revision,
    required String reason,
    required String requestId,
    int? totalMinor,
  }) async {
    _check('closeRest', write: true);
    final o = _find(workspaceId, orderId);
    if (o.closed?.requestId == requestId) return;
    final delivery = _delivery(o);
    final why = reason.trim();
    _story.note(
      o.id,
      OrderEventKind.closed,
      revision: demoCloseRest(
        o,
        delivery,
        seen: (revision: revision, totalMinor: totalMinor),
        request: (reason: why, requestId: requestId),
        prepaidMinor: deposits?.prepaidMinor(o),
        freeze: (r) => _freeze(r, o),
      ),
      reason: why,
      by: actor?.call(),
    );
    await onChanged?.call(workspaceId, orderId, why);
  }

  @override
  Future<void> cancel(String workspaceId, String orderId, {required String reason}) async {
    _check('cancel', write: true);
    final o = _find(workspaceId, orderId);
    final taken = deliveredOf(o.id, o.invoice?.id);
    // goods out, or back for good, still count; goods that all came back to be sent again do not
    if (o.status == OrderStatus.confirmed && taken.values.any((q) => !q.isZero)) {
      throw const OrderRefusal(OrderRefusalKind.state);
    }
    if (o.status == OrderStatus.confirmed && taken.isNotEmpty && await (buyerDone?.call(o.id) ?? Future.value(false))) {
      throw const OrderRefusal(OrderRefusalKind.buyerDone);
    }
    _cancel(o, reason);
    await onChanged?.call(workspaceId, orderId, reason);
  }

  /// Whether the linked buyer of an order has its own complete or closed, so that neither is cancelled. Unset, none has.
  Future<bool> Function(String orderId)? buyerDone;

  /// What the linked buyer of an order was told of one of its lines, and what it accepted. Unset, there is none.
  ({ExactQuantity sent, ExactQuantity accepted})? Function(String orderId, String lineId)? buyerTold;

  /// Whether the rest of the order [orderId] is closed and whether it is cancelled: goods leave on neither.
  ({bool closed, bool cancelled}) standing(String workspaceId, String orderId) =>
      switch (_of(workspaceId).byId(orderId)) {
        final o? => (closed: o.closed != null, cancelled: o.status == OrderStatus.cancelled),
        null => (closed: false, cancelled: false),
      };

  /// The number of the order [orderId] when its rest is closed; null for every other order.
  String? closedNumber(String workspaceId, String orderId) => switch (_of(workspaceId).byId(orderId)) {
    final o? when o.closed != null => o.reference ?? '',
    _ => null,
  };

  /// Opens the closed order [orderId] again, because the credit note [creditNumber] was cancelled, and answers its number with
  /// the reason it had been closed for. The revision its closing wrote stays in force, so only what came back is open and not
  /// the rest that was closed; its history keeps the closing beside this.
  Future<({String number, String reason})> openAgain(String workspaceId, String orderId, String creditNumber) async {
    final o = _find(workspaceId, orderId);
    final reason = o.closed?.reason ?? '';
    o.closed = null;
    _story.note(o.id, OrderEventKind.reopened, invoiceNumber: creditNumber, by: actor?.call());
    await onChanged?.call(workspaceId, orderId, '');
    return (number: o.reference ?? '', reason: reason);
  }

  /// Cancels [o] with its [reason]; only a confirmed one is.
  void _cancel(DemoOrderRow o, String reason) {
    if (o.status != OrderStatus.confirmed) throw const OrderRefusal(OrderRefusalKind.state);
    o
      ..revisions.removeWhere((r) => !r.confirmed)
      ..status = OrderStatus.cancelled
      ..cancelReason = reason;
    _story.note(o.id, OrderEventKind.cancelled, reason: reason, by: actor?.call());
  }

  @override
  Future<int> setShipDates(
    String workspaceId,
    String orderId, {
    required int expectedVersion,
    required OrderShipDatesInput input,
  }) async {
    _check('setShipDates', write: true);
    final version = demoSetShipDates(_find(workspaceId, orderId), expectedVersion: expectedVersion, input: input);
    await onShipped?.call(workspaceId);
    return version;
  }

  /// What a payment of [amountMinor] on the order that came in on [paidOn] would make, refused as the payment itself
  /// would be.
  @override
  Future<PaymentDeposit> paymentDeposit(
    String workspaceId,
    String orderId, {
    required int amountMinor,
    required DateTime paidOn,
  }) async {
    _check('paymentDeposit', write: true);
    return await deposits?.paymentDeposit(workspaceId, orderId, amountMinor, paidOn) ??
        const PaymentDeposit(PaymentDepositState.none);
  }

  /// Makes the deposit invoice a payment is still missing, once.
  @override
  Future<PaymentDeposit> makeDeposit(String workspaceId, String orderId, {required String paymentId}) async {
    _check('makeDeposit', write: true);
    return await deposits?.makeDeposit(workspaceId, orderId, paymentId) ??
        const PaymentDeposit(PaymentDepositState.none);
  }

  /// Records a payment before the invoice, as the server does: a confirmed order without an invoice, the same request
  /// once, and never more than what is left of the order's total.
  @override
  Future<String> recordPayment(
    String workspaceId,
    String orderId, {
    required OrderPaymentInput input,
    required String requestId,
  }) async {
    _check('recordPayment', write: true);
    if (deposits case final through?) return through.record(workspaceId, orderId, input, requestId);
    final o = _find(workspaceId, orderId);
    final had = o.advances.where((a) => a.requestId == requestId).firstOrNull;
    if (had != null) {
      if (!had.says(input)) throw const Refusal(code: DkCode.dkc15);
      return had.paymentId;
    }
    if (o.kind.type == OrderType.returnOrder) throw const OrderRefusal(OrderRefusalKind.returnNotMoved);
    if (o.status != OrderStatus.confirmed || o.invoice != null) throw const OrderRefusal(OrderRefusalKind.state);
    final left = o.totalInForce - o.advances.fold<int>(0, (sum, a) => sum + a.amountMinor);
    if (input.amountMinor > left) throw OrderRefusal(OrderRefusalKind.advanceTooHigh, missing: ['$left']);
    final id = 'advance-${o.id}-${o.advances.length + 1}';
    o.advances.add(DemoOrderAdvance(paymentId: id, requestId: requestId, input: input));
    return id;
  }

  @override
  Future<void> discardDraft(String workspaceId, String orderId) async {
    _check('discardDraft', write: true);
    final o = _find(workspaceId, orderId);
    final draft = o.revisions.where((r) => !r.confirmed).lastOrNull;
    if (draft == null) throw const OrderRefusal(OrderRefusalKind.state);
    o.revisions.remove(draft);
    if (o.status == OrderStatus.draft) {
      _of(workspaceId).remove(o);
      // as the server: the customer the order made for one sale goes with it; a draft was never invoiced
      oneTimeCustomers?.releaseOneTime(workspaceId, o.subjectId);
    }
  }

  /// The customer a save names, as the server reads it: [input]'s customer, or the one-time customer its party
  /// makes (a new order) or names (the draft of [orderId]); with the order a request already made, when it made
  /// one. A party with the one-time customers unset is refused as switched off, a party without a name as
  /// incomplete, and a new order naming a one-time customer as a state that does not allow it.
  Future<({String? subject, DemoOrderRow? order})> _oneTimeSubject(
    String workspaceId,
    OrderDraftInput input,
    String? orderId,
  ) async {
    final party = input.oneTimeParty;
    final port = oneTimeCustomers;
    final named = input.subjectId;
    if (party == null) {
      if (orderId == null && named != null && (port?.isOneTime(workspaceId, named) ?? false)) {
        throw const OrderRefusal(OrderRefusalKind.state, missing: ['one_time_customer']);
      }
      return (subject: named, order: null);
    }
    if (port == null) throw const OrderRefusal(OrderRefusalKind.featureOff);
    if (validateBillingParty(party).containsKey('company')) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: [oneTimePartyFact]);
    }
    if (orderId != null) return (subject: named ?? _find(workspaceId, orderId).subjectId, order: null);
    if (named != null) throw const OrderRefusal(OrderRefusalKind.incomplete, missing: [oneTimePartyFact]);
    final requestId =
        input.requestId ?? (throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['request_id']));
    final id = await port.makeOneTime(workspaceId, party, requestId: requestId);
    final table = _of(workspaceId);
    final had = [for (var i = 0; i < table.length; i++) table[i]].where((o) => o.subjectId == id).firstOrNull;
    return (subject: id, order: had);
  }

  @override
  Future<OrderFromQuote> fromQuote(String workspaceId, String quoteId) async {
    _check('fromQuote', write: true);
    final had = orderOfQuote(workspaceId, quoteId);
    if (had != null) return OrderFromQuote(orderId: had.id, replayed: true);
    return OrderFromQuote(orderId: _makeFromQuote(workspaceId, quoteId, _today).id, replayed: false);
  }

  DemoOrderRow _makeFromQuote(String workspaceId, String quoteId, DateTime on) {
    final quote = quoteOf(workspaceId, quoteId) ?? (throw const OrderRefusal(OrderRefusalKind.state));
    // as the server: a day already past on the order's date is not carried over, neither the quote's nor a line's
    final lines = _withIds([
      for (final l in quote.lines) l.withRequestedOn(demoDayNotPast(l.requestedOn, on)),
    ]);
    // as the server: each line names its quote line, and the quote line's own number where it has one (the Demo's
    // seeded quotes number no lines, so their orders name the quote alone)
    final rev = DemoOrderRevision(1, on, lines)
      ..origins = {
        for (final (i, l) in lines.indexed)
          l.lineId!: {
            'kind': 'quote',
            'id': quoteId,
            'revision': quote.revision,
            'line_id': quote.lines[i].lineId ?? l.lineId,
            'inferred': false,
            'quote_reference': quote.reference,
            'quote_line_no': quote.lines[i].lineNo,
          },
      }
      ..requestedOn = demoDayNotPast(quote.wantedOn, on)
      ..buyerReference = quote.customerReference
      ..notes = quote.notes
      ..termsProfileId = quote.termsProfileId
      ..takeUsualMethod(usualMethodOf(workspaceId, quote.subjectId), named: false);
    // as the server: the quote's way of handing over and its addresses, else those of a new order
    final said = handoverOfQuote(workspaceId, quoteId);
    if (handover case final rules?) {
      rev.header = rules.stored(workspaceId, quote.subjectId, {
        ...rev.header,
        if (!said.containsKey(DocumentHandover.modeKey)) ...rules.defaults(),
        ...said,
      }, refuse: _refuseHandover);
    }
    final o = DemoOrderRow('order-${_next++}', quote.subjectId)
      ..quoteId = quoteId
      ..quoteReference = quote.reference
      ..reference = _newReference(on) // #4996 numbered when it is created
      ..revisions.add(rev);
    _of(workspaceId).add(o);
    _story.note(o.id, OrderEventKind.created, revision: 1);
    return o;
  }

  /// The revision an order is invoiced from: the confirmed one in force; an open amendment refuses.
  DemoOrderRevision _inForce(DemoOrderRow o) {
    // a return order is a document only, as on the server
    if (o.kind.type == OrderType.returnOrder) throw const OrderRefusal(OrderRefusalKind.returnNotMoved);
    if (o.status != OrderStatus.confirmed || o.invoice != null) throw const OrderRefusal(OrderRefusalKind.state);
    if (o.revisions.any((r) => !r.confirmed)) throw const OrderRefusal(OrderRefusalKind.state);
    return o.revisions.lastWhere((r) => r.confirmed && !r.superseded);
  }

  @override
  Future<QuoteConversionPrep> prepareInvoice(
    String workspaceId,
    String orderId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) async {
    _check('prepareInvoice', write: true);
    final o = _find(workspaceId, orderId);
    final rev = _inForce(o);
    if (invoicing case final commands?) {
      final draft = StandaloneDraft(draftId: o.draft, revision: o.draftRevision, subjectMemberId: o.subjectId,
          serviceDate: serviceDate, dueOn: dueOn, buyerReference: rev.buyerReference, lines: rev.lines,
          terms: DocumentTerms(rev.termsProfileId),
          paymentMethod: rev.header[CustomerOrderHeader.paymentMethodKey] as String? ?? '');
      final prepared = await demoPrepareInvoice(
          commands, workspaceId, draft, (totalCents: rev.totalCents, currency: currency, digestKey: o.id),
          finalOf: (quoteId: o.quoteId, orderId: o.id));
      o
        ..draft = prepared.draftId
        ..draftRevision = prepared.prep.draftRevision
        ..digest = prepared.digest;
      return prepared.prep;
    }
    return QuoteConversionPrep(
      draftRevision: 1,
      missing: dueOn.isBefore(serviceDate) ? const ['due_on'] : const [],
      acceptedTotalCents: rev.totalCents,
      wouldBeTotalCents: rev.totalCents,
      currency: currency,
      contextChanged: false,
      reviewDigest: 'demo-$orderId-${rev.totalCents}',
    );
  }

  @override
  Future<QuoteConverted> invoice(
    String workspaceId,
    String orderId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    _check('invoice', write: true);
    final o = _find(workspaceId, orderId);
    if (o.invoice case final done?) return QuoteConverted(invoiceId: done.id, number: done.number, replayed: true);
    _inForce(o);
    final made = await _issue(workspaceId, o, (revision: draftRevision, requestId: requestId, digest: reviewedDigest));
    o
      ..invoice = made
      ..status = OrderStatus.invoiced;
    _story.note(o.id, OrderEventKind.invoiced, invoiceNumber: made.number);
    if (o.quoteId case final quoteId?) quoteInvoiced(workspaceId, quoteId, made);
    return QuoteConverted(invoiceId: made.id, number: made.number, replayed: false);
  }

  /// #4880 -- the invoice of [o]: issued through the space's money from the prepared draft, else the placeholder.
  Future<({String id, String? number})> _issue(
    String workspaceId,
    DemoOrderRow o,
    ({int revision, String requestId, String? digest}) review,
  ) async {
    final commands = invoicing;
    if (commands == null) {
      return (id: 'demo-order-invoice-${o.id}', number: 'INV-${(_invoice++).toString().padLeft(4, '0')}');
    }
    final draftId = o.draft ?? (throw const OrderRefusal(OrderRefusalKind.state));
    if (o.digest.isNotEmpty && review.digest != o.digest) throw const OrderRefusal(OrderRefusalKind.needsReview);
    final issued = await commands.issue(
        workspaceId: workspaceId, draftId: draftId, revision: review.revision, requestId: review.requestId);
    return (id: issued.invoiceId, number: issued.number);
  }

  /// Seeds the order of the accepted quote [quoteId], taken and confirmed on [on].
  void seedConfirmedFromQuote(String workspaceId, String quoteId, {required DateTime on}) {
    final o = _makeFromQuote(workspaceId, quoteId, on);
    _freeze(o.revisions.single..customerCodes = customerCodes?.call(o.subjectId, o.revisions.single.lines), o);
    o.status = OrderStatus.confirmed;
    _story.note(o.id, OrderEventKind.confirmed, revision: 1);
  }
}

/// How many orders a business has.
Future<int> demoOrderCount(CustomerOrderRepository orders, String workspaceId) async =>
    (await orders.ordersPage(workspaceId, const SalesListQuery(), limit: 1)).matched;
