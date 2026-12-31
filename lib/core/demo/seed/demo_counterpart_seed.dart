// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's linked businesses order from each other: Kessler Conseil's quote for the Atelier's mats was sent twice,
// 3,500.00 net and then 3,114.00, and waits on top of the Atelier's purchase orders. Two orders both have already
// (demo_shared_order_seed): a change of one waits for the Atelier, of the other the two documents differ and each side has
// said why. What the visitor sends, accepts or
// sends back in one business is there in the other in the same visit, by the server's rules.
import '../../time/calendar_days.dart';
import '../data/demo_workspace_domain.dart';
import '../data/fake_business_links.dart' show BillingPartyLink, BillingPartyLinkState;
import '../data/fake_counterparts.dart';
import '../data/fake_party_links.dart';
import '../data/quotes/demo_quotes_domain.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import '../demo_space_orders.dart';
import '../demo_spaces.dart';
import 'demo_counterpart_documents.dart';
import 'demo_counterpart_shipment.dart';
import 'demo_freelancer_seed.dart';
import 'demo_offer_domain.dart' show ServiceItem;
import 'demo_party_link_seed.dart';
import 'demo_shared_order_seed.dart';
import 'purchasing/demo_purchasing_domain.dart';

final _sessions = Expando<FakeCounterpartRepository>('shared orders');

/// The Demo's shared orders: one set, whichever business is open and whoever looks at it.
FakeCounterpartRepository demoCounterparts(DemoFixture fixture) =>
    _sessions[fixture] ??= _DemoCounterparts(fixture)._seed();

/// When Kessler Conseil sent its quote, and sent it again.
const _firstSentDaysAgo = 3, _sentAgainDaysAgo = 1;

/// When the Atelier sent the price of the bands back, and when Kessler Conseil refused what the Atelier sent in its turn.
const _priceRefusedDaysAgo = 9, _orderSentAgainDaysAgo = 8, _orderRefusedDaysAgo = 7;

/// Why the two do not agree on the price of the bands, in the words each wrote to the other.
const _whyNotDearer = 'We agreed on 6.50', _whyNotCheaper = 'The price of rubber went up';

/// The documents of the Demo's businesses behind the orders they share.
class _DemoCounterparts {
  _DemoCounterparts(this._fixture);

  final DemoFixture _fixture;
  late final FakeCounterpartRepository _shared;

  /// The day of what is laid down; null once the visitor is there.
  DateTime? _sentAt;

  /// The links of the teachers and suppliers.
  FakePartyLinkRepository get _parties =>
      demoPartyLinks(_fixture, _fixture.stores.at(DemoSpaceKey.home).buying.suppliers);

  /// The set with the quote that waits and the three orders both businesses have.
  FakeCounterpartRepository _seed() {
    _shared = FakeCounterpartRepository(
      names: (id) => demoBusinessNames(_fixture)[id] ?? '',
      clock: () => _sentAt ?? _fixture.seededAt,
      documentOf: _documentOf,
      startLimit: const LinkAutoLimit(percentTenths: 50),
      make: _make,
      makeItem: _makeItem,
      nameInOrder: _nameInOrder,
      mayRead: _mayRead,
      mayAdd: _mayAdd,
      linkOf: _linkOf,
      me: _me,
      memberId: _memberId,
      mayTakeOver: _mayTakeOver,
      documents: DemoSharedDocuments(_fixture),
      shipments: DemoSharedShipments(_fixture),
      onLinked: _follow,
      stands: (pair) async => await _customerOf(pair) != null && _supplierOf(pair) != null,
    );
    // the two lists of links say what was set here
    demoBillingPartyLinks(_fixture).autoAcceptOf = _shared.autoAcceptOf;
    _parties.autoAcceptOf = _shared.autoAcceptOf;
    final quotes = _fixture.stores.at(DemoSpaceKey.freelancer).customerQuotes;
    final quote = quotes.view(demoFreelancerSpaceId, quotes.of(demoFreelancerSpaceId).last);
    for (final (revision, daysAgo) in [
      (quote.revisions.first, _firstSentDaysAgo),
      (quote.revisions.last, _sentAgainDaysAgo),
    ]) {
      _sentAt = _daysAgo(daysAgo);
      _shared.seed(
        between: (seller: demoFreelancerSpaceId, buyer: demoFirstSpaceId),
        kind: CounterpartKind.quote,
        documentId: quote.id,
        terms: _ofQuote(quote, revision),
        revision: revision.revision,
      );
    }
    _seedCushions();
    _seedBands();
    // the rollers both state alike: three of the five are on their way
    _joined(demoRollerOrder);
    _sentAt = null;
    return _shared;
  }

  /// The time [days] before the Demo's day.
  DateTime _daysAgo(int days) => _fixture.seededAt.subtract(Duration(days: days));

  /// The cushions both have an order of: Kessler Conseil changed its own since, and that waits for the Atelier.
  void _seedCushions() {
    final row = _joined(demoCushionOrder);
    _sentAt = _daysAgo(demoCushionOrder.changedDaysAgo!);
    _shared.seedChange(
      row,
      CounterpartSide.seller,
      _saleTerms(demoCushionOrder),
      revision: demoCushionOrder.saleRevision,
    );
  }

  /// The exercise bands both have an order of, at two prices: the Atelier refused the one of Kessler Conseil, which refused
  /// the one the Atelier sent in its turn.
  void _seedBands() {
    final row = _joined(demoBandOrder);
    _sentAt = _daysAgo(demoBandOrder.confirmedDaysAgo);
    _shared.seedChange(
      row,
      CounterpartSide.seller,
      _saleTerms(demoBandOrder),
      revision: demoBandOrder.saleRevision,
      refused: (reason: _whyNotDearer, at: _daysAgo(_priceRefusedDaysAgo)),
    );
    _sentAt = _daysAgo(_orderSentAgainDaysAgo);
    final order = _purchaseOf(demoBandOrder);
    _shared.seedChange(
      row,
      CounterpartSide.buyer,
      demoPurchaseTerms(order),
      revision: order.revision,
      refused: (reason: _whyNotCheaper, at: _daysAgo(_orderRefusedDaysAgo)),
    );
  }

  /// [order] as the Atelier sent it to Kessler Conseil, which has its own of it.
  SharedOrderRow _joined(DemoSharedOrder order) {
    _sentAt = _daysAgo(order.sentDaysAgo);
    return _shared.seedJoined(
      between: (seller: demoFreelancerSpaceId, buyer: demoFirstSpaceId),
      purchaseId: order.purchaseId,
      saleId: _saleOf(order).id,
      terms: demoPurchaseTerms(_purchaseOf(order)),
      matches: order.matches,
    );
  }

  /// The Atelier's own document of [order], from its store.
  PurchaseOrder _purchaseOf(DemoSharedOrder order) =>
      _fixture.stores.at(DemoSpaceKey.home).orders.orders.byId(order.purchaseId)!;

  /// Kessler Conseil's own document of [order], from its store, by its id and its number.
  ({String id, String number}) _saleOf(DemoSharedOrder order) => demoCustomerOrders(
    _fixture,
    DemoSpaceKey.freelancer,
  ).seededWithLine(demoFreelancerSpaceId, order.lines.first.saleId);

  /// What Kessler Conseil's own document of [order] states, from its store.
  CounterpartTerms _saleTerms(DemoSharedOrder order) {
    final sales = demoCustomerOrders(_fixture, DemoSpaceKey.freelancer);
    final (:id, :number) = _saleOf(order);
    return demoSharedTerms(
      number,
      _currency(demoFreelancerSpaceId),
      demoSoldLines(sales.linesInForce(demoFreelancerSpaceId, id)),
      wantedOn: addCalendarDays(order.wantedOn(_fixture.seededAt), order.sold.laterDays),
    );
  }

  /// The Demo space of the business [id].
  DemoSpaceKey _key(String id) => DemoSpaceKey.of(id);

  /// The confirmed links of [seller] to the businesses its customers are.
  Future<List<BillingPartyLink>> _customers(String seller) async => [
    for (final l in await demoBillingPartyLinks(_fixture).linksOf(seller))
      if (l.state == BillingPartyLinkState.confirmed) l,
  ];

  /// The customer by which the seller of [pair] holds the buyer; null without a confirmed link.
  Future<String?> _customerOf(({String seller, String buyer}) pair) async =>
      (await _customers(pair.seller))
          .where((l) => l.targetWorkspaceId == pair.buyer)
          .firstOrNull
          ?.subjectId;

  /// The own link [linkId] of [workspaceId], to a customer or to a supplier; null when it has none.
  Future<OwnLink?> _linkOf(String workspaceId, String linkId) async {
    for (final l in await demoBillingPartyLinks(_fixture).linksOf(workspaceId)) {
      if (l.id != linkId) continue;
      final confirmed = l.state == BillingPartyLinkState.confirmed;
      return (partnerId: l.targetWorkspaceId, side: CounterpartSide.seller, confirmed: confirmed);
    }
    final l = _parties.supplierLink(workspaceId, linkId);
    if (l == null) return null;
    final confirmed = l.state == BillingPartyLinkState.confirmed;
    return (partnerId: l.targetWorkspaceId, side: CounterpartSide.buyer, confirmed: confirmed);
  }

  /// The name of the open person, who is the same in every business.
  Future<String> _me(String workspaceId) async => (await _fixture.profiles.fetchMyProfile())?.fullName ?? '';

  /// The member the open person is in [workspaceId].
  Future<String?> _memberId(String workspaceId) async => (await demoMemberOf(_fixture, workspaceId))?.id;

  /// Whether [memberId] still writes the orders of [side] at [workspaceId], and the shared orders are on there; who has the
  /// Demo open is not asked.
  bool _mayTakeOver(String workspaceId, CounterpartSide side, String? memberId) {
    final (features, right) = _needs(side);
    return memberId != null &&
        _runs(workspaceId, features) &&
        demoMemberHolds(_fixture, workspaceId, memberId, right);
  }

  /// The two documents of [row] say from now on when they change, the seller what it ships, and either business when it
  /// switches its functions.
  void _follow(SharedOrderRow row) {
    demoCustomerOrders(_fixture, _key(row.seller))
      ..onChanged = (workspaceId, id, reason) {
        return _shared.changed(workspaceId, CounterpartKind.salesOrder, id, reason);
      }
      ..buyerDone = _shared.buyerDone
      ..buyerTold = _shared.buyerAccepted
      ..onShipped = _shared.shipped;
    _fixture.stores.at(_key(row.buyer)).orders
      ..onEnded = (workspaceId, id, reason) {
        return _shared.changed(workspaceId, CounterpartKind.purchaseOrder, id, reason);
      }
      ..supplierSays = _shared.supplierSays
      ..onBooked = _shared.arrived
      ..onSent = _shared.shipped;
    for (final id in [row.seller, row.buyer]) {
      _fixture.space(_key(id)).workspaces.onFlags = _shared.shipped;
    }
  }

  /// The supplier by which the buyer of [pair] holds the seller; null without a confirmed link.
  String? _supplierOf(({String seller, String buyer}) pair) => _parties.supplierLinkedTo(pair.buyer, pair.seller);

  /// The businesses that are the customer [subjectId] of [seller], linked both ways.
  Future<Set<String>> _buyers(String seller, String subjectId) async => {
    for (final l in await _customers(seller))
      if (l.subjectId == subjectId && _supplierOf((seller: seller, buyer: l.targetWorkspaceId)) != null)
        l.targetWorkspaceId,
  };

  /// The businesses that are the supplier [supplierId] of [buyer], linked both ways.
  Future<Set<String>> _sellers(String buyer, String supplierId) async => {
    for (final id in demoBusinessNames(_fixture).keys)
      if (_supplierOf((seller: id, buyer: buyer)) == supplierId &&
          await _customerOf((seller: id, buyer: buyer)) != null)
        id,
  };

  /// What the document [id] of [workspaceId] shares, as it was sent; null while it cannot be shared.
  Future<SharedDocument?> _documentOf(String workspaceId, CounterpartKind kind, String id) async {
    final stores = _fixture.stores.at(_key(workspaceId));
    switch (kind) {
      case CounterpartKind.quote:
        final quote = await stores.customerQuotes.quote(workspaceId, id);
        final now = quote.current;
        if (quote.status != QuoteStatus.sent || quote.draft != null || now == null) return null;
        return (
          partners: await _buyers(workspaceId, quote.subjectId),
          revision: now.revision,
          terms: _ofQuote(quote, now),
          services: _services(now.lines),
        );
      case CounterpartKind.salesOrder:
        final order = await demoCustomerOrders(_fixture, _key(workspaceId)).orderById(workspaceId, id);
        final now = order.current;
        if (order.status != OrderStatus.confirmed || now == null) return null;
        return (
          partners: await _buyers(workspaceId, order.subjectId),
          revision: now.revision,
          terms: demoSharedTerms(
            order.reference ?? '',
            _currency(workspaceId),
            demoSoldLines(now.lines),
            wantedOn: now.requestedOn,
          ),
          services: _services(now.lines),
        );
      case CounterpartKind.purchaseOrder:
        final order = stores.orders.orders.byId(id);
        final supplier = order?.supplierId;
        if (order == null || supplier == null || order.state != PurchaseOrderState.sent) return null;
        return (
          partners: await _sellers(workspaceId, supplier),
          revision: order.revision,
          terms: demoPurchaseTerms(order),
          services: const <String>{},
        );
    }
  }

  /// The currency of the business [id].
  String _currency(String id) => demoBusiness(_fixture, id).currencyCode;

  /// What [revision] of [quote] shares.
  CounterpartTerms _ofQuote(CustomerQuote quote, QuoteRevision revision) => demoSharedTerms(
    quote.reference ?? '',
    _currency(demoFreelancerSpaceId),
    demoSoldLines(revision.lines),
    validUntil: revision.validUntil,
    wantedOn: revision.header.requestedOn,
  );

  /// The lines that are services: a service of the catalogue, a room, or time.
  Set<String> _services(List<StandaloneLine> lines) => {
    for (final l in lines)
      if (l.serviceId != null || l.supply == 'property' || const {'HUR', 'DAY', 'MIN'}.contains(l.unEceCode))
        l.lineId ?? '',
  };

  /// Makes the document of the business [workspaceId] that accepts [proposal]: a draft, and for a quote an order that is
  /// sent at once, the quote accepted with it.
  Future<MadeCounterpart> _make(String workspaceId, Counterpart proposal, String requestId) async {
    final terms = proposal.terms;
    final (businessId: partner, :documentId) = _shared.senderOf(proposal.id);
    if (proposal.origin == CounterpartKind.purchaseOrder) {
      final customer = await _customerOf((seller: workspaceId, buyer: partner));
      final saved = await demoCustomerOrders(_fixture, _key(workspaceId)).saveDraft(
        workspaceId,
        input: OrderDraftInput(
          subjectId: customer,
          requestId: requestId,
          buyerReference: terms.reference,
          lines: [for (final l in terms.lines) demoLineToSell(l)],
        ),
      );
      return (kind: CounterpartKind.salesOrder, documentId: saved.orderId);
    }
    final orders = _fixture.stores.at(_key(workspaceId)).orders;
    final order = await orders.save(
      workspaceId,
      requestId,
      PurchaseOrderDraft(
        supplierId: _supplierOf((seller: partner, buyer: workspaceId)),
        expectedOn: terms.wantedOn,
        lines: [
          for (final l in terms.lines)
            PurchaseOrderLineDraft(
              serviceId: proposal.items[l.id]?.itemId,
              description: l.description,
              quantity: l.quantity.toDouble(),
              unit: l.unit,
              unitPriceCents: l.priceWithVat?.cents ?? l.unitPriceCents,
              priceGross: l.priceWithVat != null,
              vatRatePercent: l.priceWithVat?.percent,
            ),
        ],
      ),
    );
    if (proposal.origin == CounterpartKind.quote) {
      await _fixture.stores
          .at(_key(partner))
          .customerQuotes
          .recordDecision(
            partner,
            documentId,
            QuoteDecisionInput(
              accepted: true,
              revision: proposal.revision,
              decidedOn: DateTime(_fixture.seededAt.year, _fixture.seededAt.month, _fixture.seededAt.day),
              source: 'linked_business',
            ),
          );
      await orders.markSentByLink(order.id, order.revision, '$requestId-sent');
    }
    return (kind: CounterpartKind.purchaseOrder, documentId: order.id);
  }

  /// Makes the item [line] names among the items of [workspaceId]; it is counted, not sold.
  Future<String> _makeItem(String workspaceId, Counterpart _, CounterpartLine line) async {
    final items = _fixture.space(_key(workspaceId)).money.services;
    final item = ServiceItem(
      id: 'service-${items.length + 1}',
      workspaceId: workspaceId,
      name: line.description,
      priceCents: line.unitPriceCents,
      active: true,
      stock: 0,
    );
    items.add(item);
    return item.id;
  }

  /// Names [itemId] in the line of the draft [orderId] it came from, unless the line was written anew or the order sent.
  Future<AddedOrderLine> _nameInOrder(String workspaceId, String orderId, CounterpartLine line, String itemId) async {
    final orders = _fixture.stores.at(_key(workspaceId)).orders;
    final order = orders.orders.byId(orderId);
    if (order == null || order.state != PurchaseOrderState.draft) return AddedOrderLine.asSent;
    if (order.lines.any((l) => l.serviceId == itemId)) return AddedOrderLine.named;
    final at = order.lines.where((l) => l.serviceId == null && l.description == line.description).firstOrNull?.lineNo;
    if (at == null) return AddedOrderLine.changed;
    await orders.save(
      workspaceId,
      '$orderId-$itemId',
      PurchaseOrderDraft(
        orderId: order.id,
        expectedRevision: order.revision,
        supplierId: order.supplierId,
        expectedOn: order.expectedOn,
        note: order.note,
        recipientEmail: order.recipientEmail,
        lines: [
          for (final l in order.lines)
            PurchaseOrderLineDraft(
              serviceId: l.lineNo == at ? itemId : l.serviceId,
              description: l.description,
              quantity: l.quantity,
              unit: l.unit,
              unitPriceCents: l.unitPriceCents,
              priceGross: l.priceGross,
              vatRatePercent: l.vatRatePercent,
              vatRateId: l.vatRateId,
            ),
        ],
      ),
    );
    return AddedOrderLine.named;
  }

  /// Whether [workspaceId] has the shared orders and all of [features] on.
  bool _runs(String workspaceId, Set<WorkspaceFeature> features) => effectiveFeatures(
    resolveEnabledFeatures(demoBusiness(_fixture, workspaceId).featureFlags),
  ).containsAll({WorkspaceFeature.interWorkspaceOrders, ...features});

  /// Whether [workspaceId] has all of [features] on, and the open person holds [right] there.
  Future<bool> _may(String workspaceId, Set<WorkspaceFeature> features, WorkspacePermission right) async =>
      _runs(workspaceId, features) && await demoHoldsRight(_fixture, workspaceId, right.name);

  /// What a business has on, and the right a person holds, to write the orders of [side].
  (Set<WorkspaceFeature>, WorkspacePermission) _needs(CounterpartSide side) => switch (side) {
    CounterpartSide.seller => (const {WorkspaceFeature.salesOrders}, WorkspacePermission.issueInvoices),
    CounterpartSide.buyer => (_buys, WorkspacePermission.managePurchases),
  };

  /// Whether the open person reads what [workspaceId] shares on [side].
  Future<bool> _mayRead(String workspaceId, CounterpartSide side) {
    final (features, right) = _needs(side);
    return _may(workspaceId, features, right);
  }

  /// Whether the open person makes items in [workspaceId].
  Future<bool> _mayAdd(String workspaceId) async =>
      await _may(workspaceId, {..._buys, WorkspaceFeature.stockManagement}, WorkspacePermission.manageServices) &&
      await demoHoldsRight(_fixture, workspaceId, WorkspacePermission.manageStock.name);
}

/// What a business that buys from a linked one has on.
const _buys = {WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders};
