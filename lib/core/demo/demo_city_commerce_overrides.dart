// SPDX-License-Identifier: AGPL-3.0-or-later
// City-specific purchasing and accounting repositories for the Demo.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../app/desk_members/demo_employment.dart' show demoEmployeesOf;
import '../../app/record_joining/record_joining_providers.dart';
import '../../features/money/providers/accounting_connection_providers.dart';
import '../../features/money/providers/asset_providers.dart';
import '../../features/money/providers/book_period_providers.dart';
import '../../features/money/providers/book_profile_providers.dart';
import '../../features/money/providers/business_receivables_providers.dart';
import '../../features/money/providers/charge_code_providers.dart';
import '../../features/money/providers/counterpart_providers.dart';
import '../../features/money/providers/customer_order_providers.dart';
import '../../features/money/providers/customer_quote_providers.dart';
import '../../features/money/providers/einvoice_inbox_providers.dart';
import '../../features/money/providers/item_variants_provider.dart';
import '../../features/money/providers/line_price_provider.dart';
import '../../features/money/providers/premises_lease_providers.dart';
import '../../features/money/providers/rental_charge_providers.dart';
import '../../features/money/providers/room_rental_providers.dart';
import '../../features/money/providers/sales_contribution_providers.dart';
import '../../features/money/providers/service_fulfilment_providers.dart';
import '../../features/workspace/providers/customer_kpi_providers.dart';
import '../../features/workspace/providers/item_kpi_providers.dart';
import '../../features/workspace/providers/kpi_providers.dart';
import '../../features/workspace/providers/sales_kpi_providers.dart';
import '../../features/workspace/providers/stopped_outside_providers.dart';
import '../../features/workspace/providers/vendor_kpi_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../settings/active_settings.dart';
import '../time/clock.dart';
import 'data/customer_kpi_repository.dart';
import 'data/demo_document_charges.dart';
import 'data/demo_order_deposits.dart';
import 'data/demo_orders_domain.dart'
    show
        SalesPolicyScope,
        defaultDeliveryModeOf,
        deliveryChargesOfBusiness,
        orderDiscountMost,
        partialDeliveryOfBusiness;
import 'data/demo_record_joinings.dart';
import 'data/demo_sessions.dart' show demoEngagementsNow, demoReadDesk;
import 'data/demo_workspace_domain.dart';
import 'data/fake_billing_customers.dart' show FakeBillingCustomerRepository;
import 'data/fake_business_payables.dart';
import 'data/fake_business_receivables.dart';
import 'data/fake_customer_orders.dart';
import 'data/fake_customer_quotes.dart';
import 'data/fake_remote_orders.dart' show RemoteItemHere;
import 'data/fake_stopped_outside.dart';
import 'data/item_kpi_repository.dart';
import 'data/kpi_repositories.dart';
import 'data/money/demo_goods_delivery.dart' show demoDeliveriesSeeded, demoGoodsLeaveWithInvoice;
import 'data/money/demo_outbox.dart';
import 'data/quotes/demo_quotes_domain.dart' show QuoteValidity;
import 'data/sales_kpi_repository.dart';
import 'data/vendor_kpi_repository.dart';
import 'demo_analysis_overrides.dart';
import 'demo_clock.dart' show demoSeedNow;
import 'demo_fixture.dart';
import 'demo_line_price_sources.dart';
import 'demo_purchase_order_overrides.dart';
import 'demo_purchasing_overrides.dart';
import 'demo_space_fulfilments.dart';
import 'demo_space_goods_abroad.dart' show demoGoodsAbroadOf, demoGoodsProofsOf;
import 'demo_space_ids.dart' show demoFirstSpaceId;
import 'demo_space_orders.dart';
import 'demo_space_pick.dart';
import 'demo_space_rentals.dart';
import 'demo_space_routing.dart' show kDemoInstallationId;
import 'demo_space_stores.dart' show DemoSpaceStores;
import 'routing/demo_routing_features.dart'
    show
        InMemoryCustomerContacts,
        WorkspacePermission,
        billingAccessRepositoryProvider,
        billingCustomerRepositoryProvider,
        billingPartyLinkRepositoryProvider,
        businessLinkRepositoryProvider,
        customerContactRepositoryProvider,
        goodsOnDeliveryProvider,
        linkedInvoiceRepositoryProvider,
        partyLinkRepositoryProvider,
        personalBillingAccessRepositoryProvider,
        providerFeeRepositoryProvider,
        remoteLinkRepositoryProvider,
        remoteOrderRepositoryProvider,
        supplierToldRepositoryProvider;
import 'routing/demo_space_stock_kit.dart' show DemoStocks;
import 'routing/demo_space_stock_ports.dart' show demoContributionOf, demoStockSeeded, demoSupplyOf;
import 'seed/demo_business_link_seed.dart';
import 'seed/demo_counterpart_seed.dart' show demoCounterparts;
import 'seed/demo_feature_choice_seed.dart';
import 'seed/demo_freelancer_seed.dart' show demoBillingPartyLinks, demoTellWaitingLink;
import 'seed/demo_linked_invoice_seed.dart' show demoLinkedInvoices;
import 'seed/demo_party_link_seed.dart' show demoPartyLinkEngagements, demoPartyLinks;
import 'seed/demo_purchase_seed.dart';
import 'seed/demo_remote_link_seed.dart' show demoRemoteLinks;
import 'seed/demo_remote_order_seed.dart';
import 'seed/demo_supplier_told_seed.dart' show demoSupplierTold;

DemoCapacityKpiRepository demoCapacityKpi(Ref ref, DemoFixture fixture) {
  final key = demoOpenSpace(ref);
  return DemoCapacityKpiRepository(
    plan: fixture.spaceFloorPlans.at(key),
    reservations: fixture.spaceReservations.at(key),
    now: fixture.seededAt,
    closureDays: fixture.workspaces.closureDays,
  );
}

/// The item [id] of the home space as the supplier's side of an order between two servers asks for it: its name and its variants.
Future<RemoteItemHere?> _itemHere(Ref ref, DemoFixture fixture, String id) => demoRemoteItem(
  id,
  names: {for (final s in fixture.space(DemoSpaceKey.home).money.services) s.id: s.name},
  variants: ref
      .read(itemVariantsProvider((workspaceId: demoFirstSpaceId, itemId: id)).future)
      .then((variants) => {for (final v in variants) v.id: v.label}),
);

/// What [read] answers in the scope [ref] belongs to; null once that scope is gone. The customers of a space live as long as
/// the Demo, so after a change of person or of business they may still be asked through a scope that was closed.
T? _whileOpen<T extends Object>(Ref ref, T? Function() read) => ref.mounted ? read() : null;

/// The delivery charges of the open space's quotes and orders: its kinds of charge, and what its customers say of them.
DemoDocumentCharges _documentCharges(Ref ref, DemoFixture fixture) {
  final customers = fixture.stores.at(demoOpenSpace(ref)).billingCustomers;
  return DemoDocumentCharges(
    on: () => ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.deliveryCharges),
    codes: (workspaceId) => ref.read(chargeCodeRepositoryProvider).list(workspaceId),
    heldFor: (workspaceId, subjectId) =>
        customers.policies.holdsCharges(workspaceId, SalesPolicyScope.customer, subjectId),
  );
}

/// The sales orders of the open space, reading its stock, prices, charges and settings through [ref].
FakeCustomerOrderRepository _ordersOf(Ref ref, DemoFixture fixture) {
  // an order reads what its customer and the settings say of partial deliveries: from the scope that is open now
  ref.watch(billingCustomerRepositoryProvider);
  return demoCustomerOrders(fixture, demoOpenSpace(ref))
      // with deliveries switched off, an invoice takes the goods out itself
      ..goodsLeaveWithInvoice = demoGoodsLeaveWithInvoice(on: ref.watch(goodsOnDeliveryProvider))
      // the seed's deliveries are part of what an order says was delivered
      ..deliveriesSeeded = demoDeliveriesSeeded(ref)
      // what its goods lack, from the business's own stock
      ..supplyOf = demoSupplyOf(ref, fixture)
      ..linePrices = ref.watch(linePriceReaderProvider)
      ..charges = _documentCharges(ref, fixture)
      // the largest discount on an order, as the space's settings say
      ..discountMost = (() => orderDiscountMost(ref.read(activeSettingsProvider)));
}

/// The Demo's commerce, routed to the stores each space keeps on the fixture
/// (demo_space_stores.dart): a switch of persona rebuilds this scope and
/// reaches the same stores again (#3865).
List<Override> demoCityCommerceOverrides(DemoFixture fixture) {
  // The rentals stand before the first page is drawn: laid down when a page first asks for them, the occupancy and the
  // calendar would say one figure before that page and another after it.
  demoSpaceRentals(fixture, DemoSpaceKey.home);
  // so does the request of another business that waits for the owner
  demoTellWaitingLink(fixture);
  // and the orders between two servers, whose purchase orders and sales order stand in the lists
  demoRemoteOrders(fixture);
  final stores = fixture.stores;
  final DemoSpaces<DemoPurchasing> buying = demoMapSpaces(stores, (s) => s.buying);
  final DemoSpaces<DemoSpaceBooks> figures = demoMapSpaces(stores, (s) => s.figures);
  final DemoSpaces<DemoSpaceContracts> contracts = demoMapSpaces(stores, (s) => s.figures.contracts);
  final orderSpaces = demoMapSpaces(stores, (s) => s.orders);
  return [
    // #4167 — what each business of the head's organisation is still owed,
    // from that space's own invoices.
    businessInstallationIdProvider.overrideWith((ref) => kDemoInstallationId),
    businessReceivablesRepositoryProvider.overrideWith(
      (ref) => FakeBusinessReceivablesRepository((id) {
        for (final key in DemoSpaceKey.values) {
          if (key.id == id) return fixture.space(key).money;
        }
        return null;
      }),
    ),
    // #4167 (B) — what each business has to pay, from the obligations its
    // own purchasing keeps.
    businessPayablesRepositoryProvider.overrideWith(
      (ref) => FakeBusinessPayablesRepository((id) {
        for (final key in DemoSpaceKey.values) {
          if (key.id == id) return buying.at(key).purchases;
        }
        return null;
      }),
    ),
    eInvoiceInboxRepositoryProvider.overrideWith(
      (ref) => demoPickSpace(ref, buying).inbox,
    ),
    ...demoPurchasingOverrides(buying.home, spaces: buying, fixture: fixture),
    recordJoiningsProvider
        .overrideWith((ref) => _joiningsOf(ref, stores)),
    // #4164 — each space reads its own billing customers.
    billingCustomerRepositoryProvider.overrideWith(
      (ref) => demoPickSpace<FakeBillingCustomerRepository>(ref, demoMapSpaces(stores, (s) => s.billingCustomers))
        // the grants are one set for all businesses: asked and ended when a customer becomes a member
        ..access = stores.home.billingAccess
        // whether orders may be delivered in parts, as the space's settings say
        ..policies.business = (() => partialDeliveryOfBusiness(_whileOpen(ref, () => ref.read(activeSettingsProvider))))
        // whether they bear delivery charges
        ..policies.businessCharges =
            (() => deliveryChargesOfBusiness(_whileOpen(ref, () => ref.read(activeSettingsProvider))))
        // and how the goods of a new quote or order change hands
        ..handoverMode = (() => defaultDeliveryModeOf(_whileOpen(ref, () => ref.read(activeSettingsProvider)))),
    ),
    // the persons known at the customers: one store, keyed by the space, empty until the visitor adds one
    customerContactRepositoryProvider.overrideWith((ref) => InMemoryCustomerContacts()),
    // #4164 B2 — the grants are the account's: one set, whichever space is open.
    billingAccessRepositoryProvider.overrideWith((ref) => stores.home.billingAccess),
    // the persona's own accesses, ended from Me: the same grants, whatever space is open
    personalBillingAccessRepositoryProvider.overrideWith((ref) => stores.home.billingAccess),
    // #4168 — the links are between businesses: one set, whichever space is open.
    billingPartyLinkRepositoryProvider.overrideWith((ref) {
      demoBusinessLinks(fixture); // its decisions make the opposite link too
      return demoBillingPartyLinks(fixture);
    }),
    // an issued invoice of a linked customer goes straight to that business
    ..._linkedInvoiceOverrides(fixture),
    // a quote or an order of a linked business is proposed and answered between the two
    counterpartRepositoryProvider.overrideWith((ref) => demoCounterparts(fixture)),
    businessLinkRepositoryProvider.overrideWith((ref) => demoBusinessLinks(fixture)),
    // the connections with businesses on another server: one set for the visit
    remoteLinkRepositoryProvider.overrideWith((ref) => demoRemoteLinks(fixture, () => ref.read(clockProvider).now())),
    // nothing leaves the Demo: only the one invoice e-mail nobody can confirm waits, until the visitor says whether it arrived
    stoppedOutsideRepositoryProvider.overrideWith(
      (ref) => demoStoppedOutside(DemoOutbox.of(fixture), () => ref.mounted ? ref.invalidateSelf() : null),
    ),
    // the orders with them, whose steps change the space's own purchase orders and sales orders
    remoteOrderRepositoryProvider.overrideWith((ref) => demoRemoteOrders(fixture)
      ..itemHere = (id) => _itemHere(ref, fixture, id)),
    // #4690 -- the teachers' and suppliers' links, the same way: one set.
    partyLinkRepositoryProvider.overrideWith((ref) {
      demoBusinessLinks(fixture);
      demoSupplierTold(fixture);
      return demoPartyLinkEngagements(fixture, demoPartyLinks(fixture, buying.home.suppliers), demoEngagementsNow(ref));
    }),
    ..._orderDepositOverrides(fixture),
    // the deposits of those quotes, through the same space's money
    quoteDepositPortProvider.overrideWith(
      (ref) => (ref.watch(customerQuoteRepositoryProvider) as FakeCustomerQuoteRepository).deposits,
    ),
    // #4166 — each space reads its own customer quotes.
    customerQuoteRepositoryProvider.overrideWith((ref) {
      // the space's customers say how goods change hands: they read the settings of the scope that is open now
      ref.watch(billingCustomerRepositoryProvider);
      // #4623 SO2 — the space's orders are made with it: the quote names its order.
      demoCustomerOrders(fixture, demoOpenSpace(ref));
      // #4291 — the Demo's quotes are as long-lived as its settings say.
      return demoPickSpace<FakeCustomerQuoteRepository>(
        ref,
        demoMapSpaces(stores, (s) => s.customerQuotes),
      )
        ..validity = (() => QuoteValidity.fromSettings(ref.read(activeSettingsProvider)))
        // each line at the space's configured price, as its order's
        ..linePrices = ref.watch(linePriceReaderProvider)
        ..charges = _documentCharges(ref, fixture);
    }),
    // what a person supplies about goods that cross a border
    goodsAbroadRepositoryProvider.overrideWith((ref) => demoGoodsAbroadOf(fixture, demoOpenSpace(ref))),
    goodsProofsRepositoryProvider.overrideWith((ref) => demoGoodsProofsOf(fixture, demoOpenSpace(ref))),
    // the links whose changes ask since the limit came
    linkLimitNoticesProvider.overrideWith(linkLimitNoticesOfLists),
    // the configured price of a line, from the space's own catalogue, deals and promotions
    linePriceReaderProvider.overrideWith(
      (ref) => demoLinePrices(ref, fixture.space(demoOpenSpace(ref)).money),
    ),
    // #4623 — each space reads its own sales orders.
    customerOrderRepositoryProvider.overrideWith((ref) => _ordersOf(ref, fixture)),
    // what its documents are estimated to earn, from its own stock and articles
    salesContributionReaderProvider.overrideWith((ref) => demoContributionOf(ref, fixture)),
    // #4178 — each space reads its own engagements.
    serviceFulfilmentRepositoryProvider.overrideWith(
      (ref) => demoServiceFulfilments(fixture, demoOpenSpace(ref)),
    ),
    // #3307 — the orders to their suppliers.
    ...demoPurchaseOrderOverrides(fixture, orderSpaces),
    // #3866 — every space reads its own books and accounting connection.
    ..._booksOverrides(stores),
    retentionHoldRepositoryProvider.overrideWithValue(fixture.holds),
    accountingConnectionRepositoryProvider.overrideWith(
      (ref) {
        final accounting = demoPickSpace(ref, demoMapSpaces(stores, (s) => s.accounting));
        // #3336 — retiring and reopening are the owner's, as on the server
        return accounting
          ..isOwner = () => ref.read(myMemberProvider).value?.isOwner ?? false;
      },
    ),
    ..._contractOverrides(fixture, contracts),
    featureRecordsReaderProvider.overrideWith((ref) => _DemoFeatureRecords(ref, fixture)),
    featureChoicesReaderProvider.overrideWith((ref) => DemoFeatureChoices((id) => _demoEnabled(ref, id), demoSeedNow)),
    ..._kpiOverrides(fixture, buying, orderSpaces),
    ...demoBookFigureOverrides(fixture, buying, figures),
  ];
}

/// The lease, the register and the rented rooms each space holds (#3797:
/// Leipzig's its own), and #3294 step 3 the sales figures from each space's
/// invoices and rooms.
List<Override> _contractOverrides(
  DemoFixture fixture,
  DemoSpaces<DemoSpaceContracts> contracts,
) => [
  premisesLeaseRepositoryProvider.overrideWith(
    (ref) => demoPickSpace(ref, contracts).lease,
  ),
  workspaceAssetRepositoryProvider.overrideWith(
    (ref) => demoPickSpace(ref, contracts).assets,
  ),
  // #2568 — the rooms the demo space rents.
  roomRentalRepositoryProvider.overrideWith(
    (ref) => demoPickSpace(ref, contracts).rooms,
  ),
  // #4690 — the places each space rents out, and their prices.
  spaceRentalRepositoryProvider.overrideWith(
    (ref) => demoSpaceRentals(fixture, demoOpenSpace(ref)),
  ),
  // which of these rentals are on an invoice, read from the space's own invoices
  rentalChargeRepositoryProvider.overrideWith(
    (ref) => demoRentalCharges(fixture, demoOpenSpace(ref)),
  ),
  // #3294 step 3 — the sales figures of each space, from its own invoices and
  // the rooms it rents (Leipzig rents none).
  salesKpiRepositoryProvider.overrideWith((ref) {
    final key = demoOpenSpace(ref);
    final money = fixture.spaceMoney.at(key);
    final bookings = fixture.spaceReservations.at(key);
    return DemoSalesKpiRepository(
      invoices: () => money.invoices,
      rooms: contracts.at(key).rooms,
      bookings: () => bookings.reservations,
      roomsEnabled: () => ref
          .read(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.externalRooms),
      now: fixture.seededAt,
      currency: key.currency,
      ready: demoStockSeeded(ref),
    );
  }),
];

/// The sales figures of the open space, by the Demo's own type: its lines are read one by one.
DemoSalesKpiRepository demoSalesFiguresOf(Ref ref) => ref.watch(salesKpiRepositoryProvider) as DemoSalesKpiRepository;

/// #2582 — the purchase figures over each space's own documents, in its own
/// currency; #3797 Leipzig's are its own (none yet).
List<Override> _kpiOverrides(
  DemoFixture fixture,
  DemoSpaces<DemoPurchasing> buying,
  DemoPurchaseOrderSpaces orderSpaces,
) {
  final now = fixture.seededAt;
  final purchase = demoSpacesOf(
    (key) => DemoPurchaseKpiRepository(
      purchases: buying.at(key).purchases,
      now: now,
      currency: key.currency,
      // #5294 -- what the space's own bank lines confirm of the payments.
      bankLegs: () => demoBankPaymentLegs(fixture.stores.at(key).bank),
    ),
  );
  return [
    // #3294 — the customer figures of each space, from its own money, under
    // the reader's rights as the server would decide them.
    customerKpiRepositoryProvider.overrideWith((ref) {
      final key = demoOpenSpace(ref);
      return DemoCustomerKpiRepository(
        money: fixture.spaceMoney.at(key),
        now: now,
        currency: key.currency,
        namesVisible: () => ref
            .read(myPermissionsProvider)
            .contains(WorkspacePermission.viewPersonalData),
        dunningEnabled: () => ref
            .read(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.dunning),
        ready: demoStockSeeded(ref),
      );
    }),
    purchaseKpiRepositoryProvider.overrideWith(
      (ref) => demoPickSpace(ref, purchase),
    ),
    // #3294 step 4 — the item figures over each space's own purchases and
    // the sales of its catalogue items, in its own currency.
    itemKpiRepositoryProvider.overrideWith((ref) {
      final key = demoOpenSpace(ref);
      final money = fixture.spaceMoney.at(key);
      // what an item is made of, where the business keeps stock
      final stock = key == DemoSpaceKey.home || key == DemoSpaceKey.shop ? DemoStocks.on(fixture).of(ref).ledger : null;
      return DemoItemKpiRepository(
        purchases: buying.at(key).purchases,
        invoices: () => money.invoices,
        services: () => money.services,
        now: now,
        currency: key.currency,
        ready: demoStockSeeded(ref),
        madeOf: stock?.madeOf,
        inStockUnit: stock?.inInventoryUnit,
      );
    }),
    // #3294 step 2 — the vendor figures over each space's own purchases and
    // orders, in its own currency (#3302 the twin has none).
    vendorKpiRepositoryProvider.overrideWith((ref) {
      final key = demoOpenSpace(ref);
      return DemoVendorKpiRepository(
        purchases: buying.at(key).purchases,
        now: now,
        currency: key.currency,
        orders: key == DemoSpaceKey.twin ? null : orderSpaces.at(key),
      );
    }),
  ];
}

/// What customers owe the business [workspaceId], by currency, as its page of open invoices says it.
Future<List<({String currency, int minor})>> demoOpenReceivables(Ref ref, String workspaceId) async => [
  for (final r in (await ref.read(businessReceivablesRepositoryProvider).summary(workspaceId)).rows)
    (currency: r.currency, minor: r.receivableCents),
];

/// What the business [workspaceId] owes its suppliers and its own people, by creditor, as its page of purchases says it.
Future<List<({String currency, int minor})>> demoOpenPayables(Ref ref, String workspaceId) async {
  final payables = ref.read(businessPayablesRepositoryProvider);
  return [
    for (final s in await payables.supplierBalances(workspaceId)) (currency: s.currency, minor: s.remainingCents),
    for (final p in (await payables.memberReimbursements(workspaceId)).rows)
      (currency: p.currency, minor: p.remainingCents),
  ];
}

/// How many quotes of [workspaceId] are sent, still valid and not answered, as its page of quotes marks them.
Future<int> demoOpenQuotes(Ref ref, String workspaceId) async {
  final all = await ref.read(customerQuoteRepositoryProvider).quotes(workspaceId);
  return all.where((q) => q.status == .sent && !q.expired).length;
}

/// The functions the business [workspaceId] of the Demo has switched on now.
Future<Set<WorkspaceFeature>> _demoEnabled(Ref ref, String workspaceId) async => {
  for (final workspace in await ref.read(myWorkspacesProvider.future))
    if (workspace.id == workspaceId) ...resolveEnabledFeatures(workspace.featureFlags),
};

/// Counts the records of a function from the Demo's own stores, by the same rules as the server: a rental is no booking of
/// a member, a customer met once no customer on file.
///
/// The classes of the Demo are worked out from its timetable and its till, stock and passes start anew with each visit, so
/// their functions are not in this table and no number is said for them.
class _DemoFeatureRecords implements FeatureRecordsReader {
  /// Reads through [_ref] from what the open business of the Demo holds, and from the stores of [_fixture].
  _DemoFeatureRecords(this._ref, this._fixture);

  final Ref _ref;
  final DemoFixture _fixture;

  /// The stores of the business that is open.
  DemoSpaceStores get _stores => _fixture.stores.at(demoOpenSpace(_ref));

  /// How the records of each function are counted in the business it is asked about.
  late final Map<WorkspaceFeature, Future<int> Function(String workspaceId)> _counts = {
    WorkspaceFeature.assetRegister: (id) => _length(_ref.read(workspaceAssetRepositoryProvider).fetchAssets(id)),
    WorkspaceFeature.billingCustomers: (id) => _length(_stores.billingCustomers.fetch(id)),
    WorkspaceFeature.customerQuotes: (id) => _length(_ref.read(customerQuoteRepositoryProvider).quotes(id)),
    WorkspaceFeature.externalRooms: (id) => _length(_ref.read(roomRentalRepositoryProvider).fetchPlans(id)),
    WorkspaceFeature.guestPasses: (id) => _length(_stores.guestPasses.repository.passesSold(id)),
    WorkspaceFeature.oneTimeCustomers: (id) async {
      final customers = _stores.billingCustomers;
      return await _length(customers.fetch(id, includeOneTime: true)) - await _length(customers.fetch(id));
    },
    WorkspaceFeature.placeBooking: (id) => _bookings(id, rented: false),
    WorkspaceFeature.premisesLease: (id) => _length(_ref.read(premisesLeaseRepositoryProvider).fetchLeases(id)),
    WorkspaceFeature.purchaseOrders: (id) => _length(_stores.orders.fetchOrders(id)),
    WorkspaceFeature.purchases: (id) => _length(_stores.buying.purchases.fetchPurchases(id)),
    WorkspaceFeature.salesOrders: (id) async {
      final list = await _ref.read(customerOrderRepositoryProvider).orders(id);
      return list.orders.length;
    },
    WorkspaceFeature.serviceFulfilment: (id) =>
        _length(_ref.read(serviceFulfilmentRepositoryProvider).fulfilments(id)),
    WorkspaceFeature.spaceRental: (id) => _bookings(id, rented: true),
  };

  /// How many rows [read] has.
  Future<int> _length(Future<List<Object?>> read) async => (await read).length;

  /// The bookings of the business, those rented out or the others.
  Future<int> _bookings(String workspaceId, {required bool rented}) async =>
      (await _fixture.space(demoOpenSpace(_ref)).reservations.fetchAllForExport(workspaceId))
          .where((booking) => booking.rented == rented)
          .length;

  @override
  Future<Map<WorkspaceFeature, int>> count(String workspaceId, Set<WorkspaceFeature> features) async {
    final counted = <WorkspaceFeature, int>{};
    for (final feature in features) {
      final number = await _counts[feature]?.call(workspaceId) ?? 0;
      if (number > 0) counted[feature] = number;
    }
    return counted;
  }
}

/// The books of the space that is open: who keeps them, their periods, and how the fees of its providers are taxed.
List<Override> _booksOverrides(DemoSpaces<DemoSpaceStores> stores) => [
  bookProfileRepositoryProvider.overrideWith(
    (ref) => demoPickSpace(ref, demoMapSpaces(stores, (s) => s.books)),
  ),
  bookPeriodRepositoryProvider.overrideWith(
    (ref) => demoPickSpace(ref, demoMapSpaces(stores, (s) => s.periods)),
  ),
  providerFeeRepositoryProvider.overrideWith(
    (ref) => demoPickSpace(ref, demoMapSpaces(stores, (s) => s.providerFees)),
  ),
];

/// The joinings of the business that is open. What the desk of a business sold stands once its desk is read, so that is read
/// first: a joining moves the passes. Whoever is employed there is joined with nobody.
DemoRecordJoinings _joiningsOf(Ref ref, DemoSpaces<DemoSpaceStores> stores) {
  demoReadDesk(ref);
  final employees = demoEmployeesOf(ref);
  return demoPickSpace(ref, demoMapSpaces(stores, (s) => s.recordJoinings))
    ..employees = employees;
}

/// The invoices linked businesses send each other: what the open business sent, and what it tells those that send it some.
List<Override> _linkedInvoiceOverrides(DemoFixture fixture) => [
  linkedInvoiceRepositoryProvider.overrideWith(
    (ref) => demoLinkedInvoices(
      fixture,
      workspaceId: () => ref.read(currentWorkspaceProvider).value?.id,
      now: () => ref.read(clockProvider).now(),
    ),
  ),
  // what the open business tells the suppliers that send it invoices by a link
  supplierToldRepositoryProvider.overrideWith(
    (ref) => demoSupplierTold(
      fixture,
      workspaceId: () => ref.read(currentWorkspaceProvider).value?.id,
      now: () => ref.read(clockProvider).now(),
    ),
  ),
];

/// The deposits asked of the space's orders, and the payments on those orders that have no document, through the same money.
List<Override> _orderDepositOverrides(DemoFixture fixture) {
  DemoOrderDeposits deposits(Ref ref) =>
      (ref.watch(customerOrderRepositoryProvider) as FakeCustomerOrderRepository).deposits!
        ..customerName = ((space, id) => fixture.stores.home.billingAccess.customerOf(space, id)?.displayName);
  return [
    orderDepositPortProvider.overrideWith(deposits),
    orderPaymentsLeftOutReaderProvider.overrideWith(deposits),
  ];
}
