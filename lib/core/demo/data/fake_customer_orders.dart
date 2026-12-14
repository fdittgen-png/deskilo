// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 (SO1b) -- the in-memory sales orders the Demo and the widget tests read,
// with the server's own rules (1115): a draft has no amounts but its number
// (#4996: taken when it is created), a confirmation freezes the revision, an amendment
// is another revision, a stale version is refused, a confirmed order is
// cancelled with its reason and never deleted. #4166 -- a line of a Demo quote
// or order is frozen here as the issuer freezes it (demoFrozenLine), and
// Atelier du Marché's telephone order is seeded here (seedTelephoneOrders).
// #4623 -- an accepted quote becomes one order (fromQuote, [quoteOf]); a confirmed order is invoiced once, its quote
// converted ([quoteInvoiced]); its lines in force are what the Demo delivers (linesInForce).
import '../../../features/money/domain/customer_order.dart';
import '../../time/calendar_days.dart';
import '../demo_names.dart';
import '../demo_table.dart';
import 'quotes/demo_frozen_line.dart';
import 'quotes/demo_invoice_through_money.dart';
import 'quotes/demo_quotes_domain.dart' show StandaloneDraft, StandaloneInvoiceCommands;

/// #4623 SO5 -- the lines of an order's revision in force, as the Demo's deliveries read them.
typedef DemoOrderLines = List<StandaloneLine> Function(String workspaceId, String orderId);

class FakeCustomerOrderRepository implements CustomerOrderRepository {
  FakeCustomerOrderRepository({
    this.mayIssue = _always,
    this.vatPercent = 20,
    this.currency = 'EUR',
    required this._clock,
    this.drawNumber,
  });

  /// #4996 -- the next number of a series of the space (`demoDrawNumber`), as the series page previews it; unset (the
  /// money-less widget tests), the repository counts its own.
  final String Function(String journal)? drawNumber;

  static bool _always() => true;

  /// Whether the signed-in person holds the right to issue invoices.
  bool Function() mayIssue;

  /// The Demo seller's one VAT rate.
  final int vatPercent;
  final String currency;
  final DateTime Function() _clock;

  final Map<String, DemoTable<_Order>> _byWorkspace = {};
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

  /// #4623 SO3 -- told when the order of [quoteId] is invoiced: the quote is converted with the same invoice.
  void Function(String workspaceId, String quoteId, ({String id, String? number}) invoice) quoteInvoiced =
      (_, _, _) {};
  int _invoice = 950;

  /// #4880 -- when set (the Demo always sets it), an order is invoiced through the space's own money, as every other
  /// invoice; unset, the money-less widget tests read a placeholder invoice.
  StandaloneInvoiceCommands? invoicing;
  final Set<String> _delivered = {};

  /// Marks the goods of [orderId] as all delivered.
  void markDelivered(String orderId) => _delivered.add(orderId);

  /// #4623 SO5 -- the lines of [orderId]'s revision in force, as entered (their item and unit): what the Demo delivers.
  List<StandaloneLine> linesInForce(String workspaceId, String orderId) =>
      _find(workspaceId, orderId).revisions.lastWhere((r) => r.confirmed && !r.superseded).lines;

  /// The order made from [quoteId], as the quote names it: its id, its number and its state.
  DemoOrderOfQuote? orderOfQuote(String workspaceId, String quoteId) {
    final o = _of(workspaceId).where((o) => o.quoteId == quoteId).firstOrNull;
    return o == null ? null : (id: o.id, reference: o.reference, status: o.status.name);
  }

  DemoTable<_Order> _of(String workspaceId) =>
      _byWorkspace.putIfAbsent(workspaceId, () => DemoTable<_Order>((o) => o.id));

  void _check(String call, {bool write = false}) {
    calls.add(call);
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    if (write && !mayIssue()) throw const OrderRefusal(OrderRefusalKind.notAllowed);
  }

  _Order _find(String workspaceId, String id) =>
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
    final o = _Order('order-${_next++}', subjectId)
      ..reference = _newReference(orderedOn)
      ..revisions.add(_Rev(1, orderedOn, _withIds(lines)));
    _of(workspaceId).add(o);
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
  }) {
    final rev = _Rev(1, orderedOn, _withIds(lines))
      ..requestedOn = extras.requestedOn
      ..buyerReference = extras.buyerReference
      ..notes = extras.notes;
    _freeze(rev);
    final o = _Order('order-${_next++}', subjectId)
      ..revisions.add(rev)
      ..reference = _newReference(orderedOn)
      ..status = OrderStatus.confirmed;
    _of(workspaceId).add(o);
  }

  /// Atelier du Marché's orders: a telephone order from Atelier Lumi taken on
  /// [monday], confirmed, wanted three days later -- aprons, and six mugs from
  /// the store (#4623: delivered on the Thursday); and the draft of another
  /// for Hanna Weiss, taken [today].
  void seedTelephoneOrders(String workspaceId, {required DateTime monday, required DateTime today}) {
    const aprons = StandaloneLine(description: 'Linen apron', quantity: '12', unitCode: 'piece', unitLabel: 'pc',
        unEceCode: 'C62', unitPrice: '24');
    const workshop = StandaloneLine(
      description: 'Workshop day',
      quantity: '1',
      unitCode: 'day',
      unitLabel: 'd',
      unEceCode: 'DAY',
      unitPrice: '650',
    );
    final mugs = StandaloneLine(description: DemoNames.of(DemoName.mugs), quantity: '6', unitCode: 'piece',
        unitLabel: 'pc',
        unEceCode: 'C62', unitPrice: '9.50', supply: 'goods', itemId: 'demo-item-mugs');
    seedConfirmed(
      workspaceId,
      subjectId: 'demo-customer-lumi',
      lines: [aprons, mugs],
      orderedOn: monday,
      extras: (
        requestedOn: addCalendarDays(monday, 3),
        buyerReference: 'By telephone',
        notes: 'Delivered to the shop, rue du Port.',
      ),
    );
    seedDraft(workspaceId, subjectId: 'demo-customer-weiss', lines: const [workshop], orderedOn: today);
    seedConfirmed(workspaceId, subjectId: 'demo-customer-lumi', lines: const [workshop], orderedOn: monday);
    _cancel(_of(workspaceId).last, 'Customer cancelled before delivery');
  }

  String _newReference(DateTime on) =>
      drawNumber?.call('order') ?? 'ORD-${on.year}-${(_reference++).toString().padLeft(4, '0')}';

  void _freeze(_Rev rev) {
    rev
      ..confirmed = true
      ..frozen = [for (final l in rev.lines) demoFrozenLine(l, vatPercent: vatPercent, currency: currency)]
      ..totalCents = demoFrozenTotal(rev.frozen);
  }

  static String _day(DateTime d) => d.toIso8601String().substring(0, 10);

  /// The order as `customer_order_v1` answers it, read back through the same
  /// reader the real repository uses: the Demo cannot drift from the shape.
  CustomerOrder _view(_Order o) => CustomerOrder.fromJson({
    'order_id': o.id,
    'subject_id': o.subjectId,
    'reference': o.reference,
    'status': o.status.name,
    'origin_quote_id': o.quoteId,
    'origin_quote_reference': o.quoteReference,
    'cancel_reason': o.cancelReason,
    // #4623 SO4 -- goods left: a standing order with a goods line not marked delivered (Demo: from invoices only)
    'goods_to_deliver': o.status != OrderStatus.cancelled && !_delivered.contains(o.id) &&
        o.revisions.any((r) => r.confirmed && !r.superseded && r.lines.any((l) => l.supply == 'goods')),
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
          'ordered_on': _day(r.orderedOn),
          'requested_on': r.requestedOn == null ? null : _day(r.requestedOn!),
          'buyer_reference': r.buyerReference,
          'notes': r.notes,
          'lines': r.confirmed ? r.frozen : [for (final l in r.lines) l.toWire()],
          'totals': r.confirmed ? {'total_cents': r.totalCents, 'currency': currency} : null,
          'superseded': r.superseded,
          'payment_term_profile_id': r.termsProfileId,
        },
    ],
  });

  @override
  Future<List<CustomerOrder>> orders(String workspaceId) async {
    _check('orders');
    return [for (final o in _of(workspaceId).reversed) _view(o)];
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
    final on = input.orderedOn ?? _today;
    final wanted = input.requestedOn;
    if (wanted != null && (wanted.isBefore(on) || wanted.isAfter(addCalendarDays(on, orderLongestWaitDays)))) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['requested_on']);
    }
    final o = orderId == null
        ? (_Order('order-${_next++}', input.subjectId)
            ..reference = _newReference(on)
            ..revisions.add(_Rev(1, on, const [])))
        : _find(workspaceId, orderId);
    if (o.subjectId != input.subjectId) throw const OrderRefusal(OrderRefusalKind.state);
    final rev = o.revisions.last;
    if (rev.confirmed) throw const OrderRefusal(OrderRefusalKind.state);
    if (orderId != null && expectedVersion != rev.version) throw const OrderRefusal(OrderRefusalKind.stale);
    rev
      ..orderedOn = on
      ..requestedOn = wanted
      ..buyerReference = input.buyerReference
      ..notes = input.notes
      ..lines = _withIds(input.lines);
    if (input.terms case final terms?) rev.termsProfileId = terms.profileId;
    if (orderId == null) {
      _of(workspaceId).add(o);
    } else {
      rev.version++;
    }
    return OrderSaved(orderId: o.id, revision: rev.revision, version: rev.version);
  }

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
    if (rev.lines.isEmpty || rev.lines.any((l) => l.description.isEmpty || l.quantity.isEmpty || l.unitPrice.isEmpty)) {
      throw const OrderRefusal(OrderRefusalKind.incomplete, missing: ['line_1']);
    }
    for (final earlier in o.revisions.where((r) => r.confirmed)) {
      earlier.superseded = true;
    }
    _freeze(rev);
    o
      ..reference ??= _newReference(rev.orderedOn)
      ..status = OrderStatus.confirmed;
    return OrderConfirmed(orderId: o.id, reference: o.reference!, revision: revision, replayed: false);
  }

  @override
  Future<OrderSaved> amend(String workspaceId, String orderId) async {
    _check('amend', write: true);
    final o = _find(workspaceId, orderId);
    if (o.status != OrderStatus.confirmed || !o.revisions.last.confirmed) {
      throw const OrderRefusal(OrderRefusalKind.state);
    }
    final last = o.revisions.last;
    final next = _Rev(last.revision + 1, last.orderedOn, last.lines)
      ..requestedOn = last.requestedOn
      ..buyerReference = last.buyerReference
      ..notes = last.notes
      ..termsProfileId = last.termsProfileId;
    o.revisions.add(next);
    return OrderSaved(orderId: o.id, revision: next.revision, version: next.version);
  }

  @override
  Future<void> cancel(String workspaceId, String orderId, {required String reason}) async {
    _check('cancel', write: true);
    final o = _find(workspaceId, orderId);
    _cancel(o, reason);
  }

  void _cancel(_Order o, String reason) {
    if (o.status != OrderStatus.confirmed) throw const OrderRefusal(OrderRefusalKind.state);
    o
      ..revisions.removeWhere((r) => !r.confirmed)
      ..status = OrderStatus.cancelled
      ..cancelReason = reason;
  }

  @override
  Future<void> discardDraft(String workspaceId, String orderId) async {
    _check('discardDraft', write: true);
    final o = _find(workspaceId, orderId);
    final draft = o.revisions.where((r) => !r.confirmed).lastOrNull;
    if (draft == null) throw const OrderRefusal(OrderRefusalKind.state);
    o.revisions.remove(draft);
    if (o.status == OrderStatus.draft) _of(workspaceId).remove(o);
  }

  @override
  Future<OrderFromQuote> fromQuote(String workspaceId, String quoteId) async {
    _check('fromQuote', write: true);
    final had = orderOfQuote(workspaceId, quoteId);
    if (had != null) return OrderFromQuote(orderId: had.id, replayed: true);
    return OrderFromQuote(orderId: _makeFromQuote(workspaceId, quoteId, _today).id, replayed: false);
  }

  _Order _makeFromQuote(String workspaceId, String quoteId, DateTime on) {
    final quote = quoteOf(workspaceId, quoteId) ?? (throw const OrderRefusal(OrderRefusalKind.state));
    final rev = _Rev(1, on, _withIds(quote.lines))
      ..buyerReference = quote.customerReference
      ..notes = quote.notes
      ..termsProfileId = quote.termsProfileId;
    final o = _Order('order-${_next++}', quote.subjectId)
      ..quoteId = quoteId
      ..quoteReference = quote.reference
      ..reference = _newReference(on) // #4996 numbered when it is created
      ..revisions.add(rev);
    _of(workspaceId).add(o);
    return o;
  }

  /// The revision an order is invoiced from: the confirmed one in force; an open amendment refuses.
  _Rev _inForce(_Order o) {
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
      final draft = StandaloneDraft(draftId: o.draft, subjectMemberId: o.subjectId, serviceDate: serviceDate,
          dueOn: dueOn, buyerReference: rev.buyerReference, lines: rev.lines, terms: DocumentTerms(rev.termsProfileId));
      final prepared = await demoPrepareInvoice(
          commands, workspaceId, draft, (totalCents: rev.totalCents, currency: currency, digestKey: o.id));
      o
        ..draft = prepared.draftId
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
    if (o.quoteId case final quoteId?) quoteInvoiced(workspaceId, quoteId, made);
    return QuoteConverted(invoiceId: made.id, number: made.number, replayed: false);
  }

  /// #4880 -- the invoice of [o]: issued through the space's money from the prepared draft, else the placeholder.
  Future<({String id, String? number})> _issue(
    String workspaceId,
    _Order o,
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
    _freeze(o.revisions.single);
    o.status = OrderStatus.confirmed;
  }
}

/// #4623 SO2 -- the order of a quote as the quote names it: its id, its number and its state.
typedef DemoOrderOfQuote = ({String id, String? reference, String status});

/// #4623 SO2 -- what an order takes from its accepted quote.
typedef DemoQuoteForOrder = ({
  String subjectId,
  String? reference,
  List<StandaloneLine> lines,
  String customerReference,
  String notes,
  String? termsProfileId,
});

class _Order {
  _Order(this.id, this.subjectId);

  final String id;
  final String subjectId;
  String? reference;
  OrderStatus status = OrderStatus.draft;
  String cancelReason = '';
  String? quoteId;
  String? quoteReference;
  ({String id, String? number})? invoice;
  final List<_Rev> revisions = [];

  /// #4880 -- the invoice draft prepared in the space's money, and the digest a changed total is reviewed against.
  String? draft;
  String digest = '';
}

class _Rev {
  _Rev(this.revision, this.orderedOn, List<StandaloneLine> lines) : lines = [...lines];

  final int revision;
  DateTime orderedOn;
  DateTime? requestedOn;
  List<StandaloneLine> lines;
  String buyerReference = '';
  String notes = '';
  int version = 1;
  bool confirmed = false;
  bool superseded = false;
  int totalCents = 0;
  String? termsProfileId;

  /// The invoice line snapshots of a confirmed revision.
  List<Map<String, Object?>> frozen = const [];
}
