// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3865 — what each Demo space keeps for the whole session: its purchases,
// suppliers, received invoices, orders, bank statement, book profile, book
// periods, accounting connection, lease, register and rooms. The stores
// live on the fixture, which outlives a change of persona, so what a
// visitor recorded is still there after "View as"; a Reset builds a new
// fixture and so gives the seeded state. The scope only routes to them
// (demo_city_commerce_overrides.dart, demo_space_routing.dart).
//
// #3302, #3797, #3866 — the two spaces that start empty, the development
// twin and Leipzig, have stores of their own: a record made in one is never
// read, or written, in another.
import 'data/accounting_connection_repository.dart';
import 'data/asset_valuation_repository.dart';
import 'data/bank_statement_demo_seed.dart';
import 'data/bank_statement_repository.dart';
import 'data/book_period_repository.dart';
import 'data/book_profile_repository.dart';
import 'data/demo_class_week.dart' show demoClassesOf;
import 'data/demo_cost_allocation_repository.dart';
import 'data/demo_customer_to_member.dart';
import 'data/demo_customers_domain.dart' show CustomerVatId;
import 'data/demo_feature_gate.dart';
import 'data/demo_money.dart';
import 'data/demo_record_joinings.dart';
import 'data/demo_record_numbers.dart';
import 'data/demo_sessions.dart' show demoDeskHoldingsOf;
import 'data/demo_workspace_domain.dart';
import 'data/einvoice_inbox_repository.dart';
import 'data/fake_billing_customers.dart';
import 'data/fake_customer_orders.dart';
import 'data/fake_customer_quotes.dart';
import 'data/lease_commitment_repository.dart';
import 'data/money/demo_customer_statement.dart';
import 'data/money/demo_payment_apply.dart' show demoStillDue;
import 'data/premises_lease_repository.dart';
import 'data/provider_fee_repository.dart';
import 'data/purchase_order_repository.dart';
import 'data/purchase_repository.dart';
import 'data/room_rental_repository.dart';
import 'data/supplier_repository.dart';
import 'data/workspace_asset_repository.dart';
import 'data/workspace_repository.dart';
import 'demo_analysis_overrides.dart';
import 'demo_fixture.dart';
import 'demo_guest_pass_overrides.dart';
import 'demo_place_use.dart';
import 'demo_plan_places.dart';
import 'demo_purchase_order_overrides.dart';
import 'demo_space_ids.dart';
import 'demo_space_orders.dart' show demoCustomerCodes, demoCustomerOrders;
import 'demo_space_quotes.dart';
import 'demo_spaces.dart';
import 'demo_trade_city_commerce.dart';
import 'demo_trade_city_space.dart';
import 'seed/demo_asset_seed.dart';
import 'seed/demo_beans_bill_seed.dart';
import 'seed/demo_billing_access_seed.dart';
import 'seed/demo_billing_customer_seed.dart';
import 'seed/demo_book_period_seed.dart';
import 'seed/demo_city_books_seed.dart';
import 'seed/demo_city_purchase_seed.dart';
import 'seed/demo_freelancer_seed.dart';
import 'seed/demo_house_seed.dart' show demoHouseCountry;
import 'seed/demo_lease_seed.dart';
import 'seed/demo_linked_invoice_seed.dart';
import 'seed/demo_london_seed.dart';
import 'seed/demo_main_books_seed.dart';
import 'seed/demo_party_link_seed.dart' show demoPracticeKesslerSupplier, demoShopKesslerSupplier;
import 'seed/demo_pilates_seed.dart';
import 'seed/demo_practice_seed.dart' show demoPracticeCountry;
import 'seed/demo_purchase_order_seed.dart';
import 'seed/demo_purchase_seed.dart';
import 'seed/demo_room_seed.dart';
import 'seed/demo_session_seed.dart'
    show demoStudioDaliaMemberId, demoStudioDaliaSupplier, demoStudioEmilMemberId, demoStudioEmilSupplier;
import 'seed/demo_shared_order_seed.dart';
import 'seed/demo_shop_seed.dart' show seedShopBillingCustomers;
import 'seed/demo_studio_activities.dart' show demoStudioTutorSupplier;
import 'seed/demo_studio_fees.dart' show seedStudioFeeBill;
import 'seed/demo_studio_former_customer.dart' show seedStudioBillingCustomers;
import 'seed/demo_studio_history_money.dart' show demoStudioHistoryOf;
import 'seed/demo_supplier_told_seed.dart' show demoSupplierToldBook;
import 'seed/demo_take_on_seed.dart' show demoPracticeSuppliers;
import 'seed/demo_trade_city_seed.dart';
import 'seed/demo_valuation_seed.dart';
import 'seed/purchasing/demo_arrived_einvoices_seed.dart';

/// One space's session stores.
class DemoSpaceStores {
  DemoSpaceStores({
    required this.fixture,
    required this.key,
    required this.buying,
    required this.orders,
    required this.bank,
    required this.books,
    required this.periods,
    required this.accounting,
    required this.figures,
  });

  /// The money store and the leases write their periods where the space's commitments page lists them, and the money knows
  /// which days of the books are closed.
  void _shareContractPeriods() {
    bank.money
      ..contractPeriods = figures.commitments
      ..booksClosedOn = periods.closedOn;
    figures.contracts.lease.periods = DemoLeasePeriods(figures.commitments, clock: bank.money.clock);
  }

  /// The leases know the plan of their space, so a place, what it is part of and what is part of it are held together, and what
  /// stands on it.
  void _placeLeases() => figures.contracts.lease
    ..plan = (() => demoPlanPlaces(fixture.space(key), key))
    ..use = DemoPlaceUse(fixture.space(key), key);

  /// The bank names a customer who is no member, as the server does; the page knows the members' names itself.
  /// It names who of the business recorded a payment too.
  void _nameBankCustomers() => bank
    ..memberName = ((id) =>
        billingCustomers.of(key.id).where((p) => p.subjectId == id).map((p) => p.displayName).firstOrNull ?? '')
    ..recorderName = ((id) => fixture.space(key).workspaces.memberNames[id] ?? '');

  /// The inbox tells whose an arrived invoice is by the numbers the business holds when it is filed; the reference
  /// business's platform has handed two over, and a linked business sent one to the practice.
  void _receiveEInvoices() {
    ({String vatId, String legalId}) own() {
      final row = fixture.workspaces.workspaces.where((w) => w.id == key.id).firstOrNull;
      return (vatId: row?.vatId ?? '', legalId: row?.legalId ?? '');
    }

    buying.inbox
      ..now = (() => fixture.seededAt)
      ..ownNumbers = own
      ..gates = (() => demoInboxGates(fixture, key.id))
      ..onOpened = demoSupplierToldBook(fixture).opened
      ..orderNamed = ((supplier, said) => demoOrderNamed(orders.orders, supplier, said));
    if (key == DemoSpaceKey.practice) seedDemoLindnerDelivery(fixture, buying.inbox);
    if (key != DemoSpaceKey.home) return;
    seedDemoArrivedEInvoices(buying.inbox, fixture.seededAt, legalId: own().legalId);
  }

  final DemoFixture fixture;
  final DemoSpaceKey key;
  final DemoPurchasing buying;
  final FakePurchaseOrderRepository orders;
  final FakeBankStatementRepository bank;
  final FakeBookProfileRepository books;
  final FakeBookPeriodRepository periods;

  /// How the fees of the space's payment providers are taxed.
  late final FakeProviderFeeRepository providerFees = FakeProviderFeeRepository(
    today: fixture.seededAt,
    connected: () => fixture.space(key).money.paymentProviders,
    periods: periods,
  );
  final FakeAccountingConnectionRepository accounting;
  final DemoSpaceBooks figures;

  /// #3846 — kept for the session like the rest, so the rules a visitor
  /// records for the cost allocation survive a switch of persona.
  late final DemoCostAllocationRepository allocation = demoCostAllocation(
    fixture,
    key,
    buying.purchases,
  );

  /// #3846 — the passes the space sells, and the rights they are sold under.
  late final DemoGuestPasses guestPasses = demoGuestPasses(fixture, key);

  /// #4164 — the space's billing customers (the Demo's reference
  /// organisation seeds three; every other space starts with none).
  late final FakeBillingCustomerRepository billingCustomers = switch (key) {
    DemoSpaceKey.home => seedDemoBillingCustomers(demoFirstSpaceId),
    // #4168 — the freelancer's customers, none with an account here.
    DemoSpaceKey.freelancer => seedFreelancerBillingCustomers(),
    DemoSpaceKey.shop => seedShopBillingCustomers(),
    // whoever left the studio and still buys from it
    DemoSpaceKey.studio => seedStudioBillingCustomers(),
    _ => FakeBillingCustomerRepository(),
  }
    // a customer who becomes a member stands among the members of the same business
    ..members = DemoCustomerToMember(fixture.space(key).workspaces)
    ..hasOpenInvoice = _hasOpenInvoice
    ..hasRunningOrder = ((id) => demoCustomerOrders(fixture, key).running(key.id, id))
    ..requireCustomers = ((id) => DemoMoneyFunctions(fixture.space(key).workspaces)
      .require(WorkspaceFeature.billingCustomers, id, oneOf: const [WorkspacePermission.manageBillingCustomers]))
    ..personOf = _personOf
    ..vatNumbers.checks = fixture.viesChecks
    ..vatNumbers.requireInvoices = ((id) => DemoMoneyFunctions(fixture.space(key).workspaces)
      .require(WorkspaceFeature.standaloneInvoicing, id, oneOf: const [WorkspacePermission.manageBillingCustomers]));

  /// The VAT number and the country in the profile of the member [memberId], '' for what it does not say.
  CustomerVatId _personOf(String _, String memberId) {
    final space = fixture.space(key).workspaces;
    final member = [space.myMember, ...space.otherMembers].where((m) => m.id == memberId).firstOrNull;
    final profile = fixture.profiles.profiles.where((p) => p.id == member?.userId).firstOrNull;
    return (vatId: profile?.vatId ?? '', country: profile?.countryCode ?? '');
  }

  /// Whether an invoice of [memberId] is still to be paid, as the server reads it: one that was voided, and a credit note,
  /// is no invoice to pay.
  bool _hasOpenInvoice(String memberId) {
    final money = fixture.space(key).money;
    return money.invoices.any(
      (i) => i.memberId == memberId && !i.isVoided && i.creditOfInvoiceId == null && demoStillDue(money, i) > 0,
    );
  }

  /// The records of this space that were joined.
  late final DemoRecordJoinings recordJoinings = _spaceRecordJoinings(
    fixture,
    key,
    billingCustomers,
    demoCustomerOrders(fixture, key),
    customerQuotes,
  );

  /// #4164 B2 — the account's billing-access grants, kept for the session.
  late final billingAccess = seedDemoBillingAccess(fixture);

  /// #4166 — the space's customer quotes (the Demo's reference organisation
  /// seeds two; every other space starts with none).
  late final FakeCustomerQuoteRepository customerQuotes = demoSpaceQuotes(fixture, key, billingCustomers);

  /// #3846 — the customer statement of the space's own money.
  late final statement = demoCustomerStatementReader(
    fixture.space(key),
  );
}

/// The stores of the space [key], built for [fixture]'s session (when first
/// read, see `DemoFixture.stores`).
DemoSpaceStores buildDemoSpaceStores(DemoFixture fixture, DemoSpaceKey key) =>
    _storesOf(fixture, key)
      .._nameBankCustomers()
      .._shareContractPeriods()
      .._placeLeases()
      .._receiveEInvoices();

/// The stores of [key] as its seed makes them.
DemoSpaceStores _storesOf(DemoFixture fixture, DemoSpaceKey key) =>
    switch (key) {
      DemoSpaceKey.home => _home(fixture, _orders(fixture)),
      DemoSpaceKey.leipzig => _leipzig(fixture),
      DemoSpaceKey.london => _london(fixture, _orders(fixture)),
      DemoSpaceKey.newYork => _newYork(fixture, _orders(fixture)),
      DemoSpaceKey.zurich => _trade(fixture, DemoSpaceKey.zurich, demoZurich, fixture.zurich),
      DemoSpaceKey.milan => _trade(fixture, DemoSpaceKey.milan, demoMilan, fixture.milan),
      DemoSpaceKey.practice => _practice(fixture),
      DemoSpaceKey.house => _house(fixture),
      DemoSpaceKey.freelancer => _freelancer(fixture),
      DemoSpaceKey.shop => _shop(fixture), // #4954
      // #4352 -- the supplier Emil's own studio is, whom his engagement names
      DemoSpaceKey.studio => _withPurchases(
        fixture,
        key,
        seed: (bought) => seedStudioFeeBill(bought, demoStudioHistoryOf(fixture.space(key).money)!),
      )
        ..buying.suppliers.suppliers.addAll([demoStudioEmilSupplier, demoStudioDaliaSupplier, demoStudioTutorSupplier]),
      DemoSpaceKey.pilates => _withPurchases(
        fixture,
        key,
        seed: (purchases) => seedPilatesPurchases(purchases, fixture.seededAt),
      ),
      DemoSpaceKey.twin => _twin(fixture),
    };

_Orders _orders(DemoFixture fixture) =>
    (buying, money, currency, {seeded = false}) =>
        demoPurchaseOrders(fixture, buying, money, currency, seeded: seeded);

/// An empty space's stores: no orders, no bank statement yet.
DemoSpaceStores _empty(
  DemoFixture fixture,
  DemoSpaceKey key,
  DemoPurchasing buying,
  _EmptySpaceStores books,
  DemoMoney money,
) => DemoSpaceStores(
  fixture: fixture,
  key: key,
  buying: buying,
  orders: demoPurchaseOrders(fixture, buying, money, 'EUR'),
  bank: FakeBankStatementRepository(money: money, today: fixture.seededAt),
  books: books.books,
  periods: books.periods,
  accounting: books.accounting,
  figures: books.figures,
);

DemoSpaceStores _leipzig(DemoFixture fixture) {
  final buying = _leipzigPurchasing(fixture);
  return _empty(
    fixture,
    DemoSpaceKey.leipzig,
    buying,
    _leipzigStores(fixture, buying),
    fixture.secondSpace.money,
  );
}

/// #3863 — the practice's own purchases and books: it recorded no purchase
/// yet. Its suppliers are the linked business Kessler Conseil and those a file
/// brought.
DemoSpaceStores _practice(DemoFixture fixture) {
  final buying = DemoPurchasing(
    suppliers: FakeSupplierRepository()
      ..suppliers.addAll([
        demoPracticeKesslerSupplier(),
        ...demoPracticeSuppliers.values,
      ]),
    inbox: FakeEInvoiceInboxRepository(),
    purchases: FakePurchaseRepository(
      actor: () => fixture.activeMemberId,
      workspaceId: demoPracticeSpaceId,
    ),
  );
  return _empty(
    fixture,
    DemoSpaceKey.practice,
    buying,
    _emptyBooks(
      fixture,
      FakeBookProfileRepository(
        money: fixture.practice.money,
        purchases: buying.purchases,
        country: demoPracticeCountry,
      ),
    ),
    fixture.practice.money,
  );
}

/// #4168 / #4365 — a business outside the organisation with purchases of its own: Kessler Conseil's (the printer's
/// unpaid bill) and the Épicerie du Marché's (none yet).
DemoSpaceStores _withPurchases(DemoFixture fixture, DemoSpaceKey key, {void Function(FakePurchaseRepository)? seed}) {
  final buying = DemoPurchasing(
    suppliers: FakeSupplierRepository(),
    inbox: FakeEInvoiceInboxRepository(),
    purchases: FakePurchaseRepository(
      actor: () => fixture.activeMemberId,
      workspaceId: key.id,
      functionalCurrency: key.currency,
    ),
  );
  seed?.call(buying.purchases);
  final money = fixture.space(key).money;
  return _empty(fixture, key, buying, _emptyBooks(fixture, FakeBookProfileRepository(money: money, purchases: buying.purchases)), money);
}

/// #4954 -- the shop's stores: its roaster and one order of beans awaited, for its one purchase-to-sale cycle.
DemoSpaceStores _shop(DemoFixture fixture) {
  final stores = _withPurchases(fixture, DemoSpaceKey.shop);
  seedDemoShopOrder(stores.buying.suppliers, stores.orders, fixture.seededAt);
  stores.buying.suppliers.suppliers.add(demoShopKesslerSupplier());
  return stores;
}

/// Kessler Conseil's stores: the printer it buys from, and that one's bill.
DemoSpaceStores _freelancer(DemoFixture fixture) {
  final stores = _withPurchases(fixture, DemoSpaceKey.freelancer);
  seedFreelancerPurchases(stores.buying.suppliers, stores.buying.purchases, fixture.seededAt);
  seedFreelancerPurchaseOrder(stores.orders, fixture.seededAt);
  return stores;
}

/// #4005 — the house abroad's own purchases and books, empty: it is new.
DemoSpaceStores _house(DemoFixture fixture) {
  final buying = DemoPurchasing(
    suppliers: FakeSupplierRepository(),
    inbox: FakeEInvoiceInboxRepository(),
    purchases: FakePurchaseRepository(
      actor: () => fixture.activeMemberId,
      workspaceId: demoHouseSpaceId,
    ),
  );
  return _empty(
    fixture,
    DemoSpaceKey.house,
    buying,
    _emptyBooks(
      fixture,
      FakeBookProfileRepository(
        money: fixture.space(DemoSpaceKey.house).money,
        purchases: buying.purchases,
        country: demoHouseCountry,
      ),
    ),
    fixture.space(DemoSpaceKey.house).money,
  );
}

DemoSpaceStores _twin(DemoFixture fixture) => _empty(
  fixture,
  DemoSpaceKey.twin,
  fixture.twin.purchasing,
  _twinStores(fixture),
  fixture.twin.money,
);

typedef _Orders =
    FakePurchaseOrderRepository Function(
      DemoPurchasing buying,
      DemoMoney money,
      String currency, {
      bool seeded,
    });

DemoSpaceStores _home(DemoFixture fixture, _Orders orders) {
  final now = fixture.seededAt;
  final buying = seedDemoPurchasing(
    now,
    money: fixture.money,
    actor: () => fixture.activeMemberId,
    workspaceId: demoFirstSpaceId,
  );
  // #2365 last year's books, closed and exported; #2370 the studio's Pennylane connection.
  final periods = seedDemoStudioPeriods(now, actor: fixture.actor.memberId);
  final homeOrders = orders(buying, fixture.money, 'EUR', seeded: true);
  seedDemoBeansBill(buying.purchases, homeOrders, now); // #4173 the shop's beans bill, part-paid
  seedDemoSharedPurchaseOrders(homeOrders, now);
  return DemoSpaceStores(
    fixture: fixture,
    key: DemoSpaceKey.home,
    buying: buying,
    orders: homeOrders,
    bank: seedDemoBankStatements(fixture.money, now, bills: DemoPurchaseBankBills(buying.purchases, demoFirstSpaceId)),
    // #1869 in memory; #2365 posts the demo money and its supplier bills.
    books: demoMainBooks(fixture, buying),
    periods: periods,
    accounting: seedDemoAccountingConnections(periods, now),
    figures: (
      contracts: (
        // #2569 the lease the space holds as tenant, #2576 the equipment it
        // bought, #2568 the rooms it rents.
        assets: seedDemoAssets(now),
        lease: seedDemoLease(now),
        rooms: seedDemoRooms(now),
      ),
      valuations: seedDemoBookValues(now),
      commitments: seedDemoCommitments(now),
    ),
  )..wireDemoExpected(); // #5203 -- the bank reads what the lease expects
}

DemoSpaceStores _london(DemoFixture fixture, _Orders orders) {
  final now = fixture.seededAt;
  final buying = cityPurchasing(
    now,
    tenant: false,
    actor: () => fixture.activeMemberId,
    siteIds: [demoLondonSiteId, 'uk-site-islington', 'uk-site-hackney'],
  );
  final accounting = cityAccounting(now, sage: true);
  return DemoSpaceStores(
    fixture: fixture,
    key: DemoSpaceKey.london,
    buying: buying,
    orders: orders(buying, fixture.london.money, 'GBP', seeded: true),
    bank: seedCityBankStatement(fixture.london.money, now, 'uk', 'GBP'),
    books: cityBooks(
      fixture.london.money,
      now,
      workspaceId: demoLondonSpaceId,
      siteId: demoLondonSiteId,
      external: true,
      purchases: buying.purchases,
    ),
    periods: accounting.books,
    accounting: accounting,
    figures: (
      contracts: (
        assets: cityAssets(
          now,
          tenant: false,
          sites: ['Camden Yard', 'Islington Studio', 'Hackney Studio'],
        ),
        lease: FakePremisesLeaseRepository(),
        rooms: FakeRoomRentalRepository(currency: 'GBP'),
      ),
      valuations: FakeAssetValuationRepository(),
      commitments: FakeLeaseCommitmentRepository(),
    ),
  );
}

DemoSpaceStores _newYork(DemoFixture fixture, _Orders orders) {
  final now = fixture.seededAt;
  final buying = cityPurchasing(
    now,
    tenant: true,
    actor: () => fixture.activeMemberId,
    siteIds: [
      'ny-site-main',
      'ny-site-brooklyn',
      'ny-site-queens',
      'ny-site-bronx',
      'ny-site-harlem',
    ],
  );
  final accounting = cityAccounting(now, sage: false);
  return DemoSpaceStores(
    fixture: fixture,
    key: DemoSpaceKey.newYork,
    buying: buying,
    orders: orders(buying, fixture.newYork.money, 'USD', seeded: true),
    bank: seedCityBankStatement(fixture.newYork.money, now, 'ny', 'USD'),
    books: cityBooks(
      fixture.newYork.money,
      now,
      workspaceId: demoNewYorkSpaceId,
      siteId: 'ny-site-main',
      external: false,
      purchases: buying.purchases,
    ),
    periods: accounting.books,
    accounting: accounting,
    figures: (
      contracts: (
        assets: cityAssets(
          now,
          tenant: true,
          sites: [
            'Hudson House',
            'Brooklyn Studio',
            'Queens Studio',
            'Bronx Studio',
            'Harlem Studio',
          ],
        ),
        lease: newYorkLease(now),
        rooms: FakeRoomRentalRepository(currency: 'USD'),
      ),
      valuations: FakeAssetValuationRepository(),
      commitments: newYorkCommitments(now),
    ),
  );
}

/// #3832 — a trade city's stores, in its own currency; it orders nothing yet.
DemoSpaceStores _trade(
  DemoFixture fixture,
  DemoSpaceKey key,
  DemoTradeCity city,
  DemoTradeCityData data,
) {
  final trade = demoTradeCityStores(fixture, city, data);
  return DemoSpaceStores(
    fixture: fixture,
    key: key,
    buying: trade.buying,
    orders: demoPurchaseOrders(
      fixture,
      trade.buying,
      data.money,
      city.currency,
    ),
    bank: seedCityBankStatement(
      data.money,
      fixture.seededAt,
      city.prefix,
      city.currency,
    ),
    books: trade.books,
    periods: trade.accounting.books,
    accounting: trade.accounting,
    figures: (
      contracts: trade.contracts,
      valuations: FakeAssetValuationRepository(),
      commitments: FakeLeaseCommitmentRepository(),
    ),
  );
}

/// One empty space's books: the profile over its own money, the periods and
/// the accounting connection that closes them, and its contracts.
typedef _EmptySpaceStores = ({
  FakeBookProfileRepository books,
  FakeBookPeriodRepository periods,
  FakeAccountingConnectionRepository accounting,
  DemoSpaceBooks figures,
});

/// #3302 — the twin's books, lease, assets and rentals are its own, and
/// empty: nothing of production answers for the development side.
_EmptySpaceStores _twinStores(DemoFixture fixture) => _emptyBooks(
  fixture,
  FakeBookProfileRepository(
    money: fixture.twin.money,
    purchases: fixture.twin.purchasing.purchases,
  ),
);

/// #3797 — Leipzig's own purchases, empty: a space a few weeks old has
/// bought nothing yet, and says so.
DemoPurchasing _leipzigPurchasing(DemoFixture fixture) => DemoPurchasing(
  suppliers: FakeSupplierRepository(),
  inbox: FakeEInvoiceInboxRepository(),
  purchases: FakePurchaseRepository(
    actor: () => fixture.activeMemberId,
    workspaceId: demoSecondSpaceId,
  ),
);

/// #3866 — Leipzig's own books over its own money and purchases, empty.
_EmptySpaceStores _leipzigStores(
  DemoFixture fixture,
  DemoPurchasing purchasing,
) => _emptyBooks(
  fixture,
  FakeBookProfileRepository(
    money: fixture.secondSpace.money,
    purchases: purchasing.purchases,
    country: fixture.secondSpace.workspaces.workspaces.first.countryCode,
  ),
);

_EmptySpaceStores _emptyBooks(
  DemoFixture fixture,
  FakeBookProfileRepository profile,
) {
  final periods = FakeBookPeriodRepository(today: fixture.seededAt);
  return (
    books: profile,
    periods: periods,
    accounting: FakeAccountingConnectionRepository(
      books: periods,
      today: fixture.seededAt,
    ),
    figures: (
      contracts: (
        assets: FakeWorkspaceAssetRepository(),
        lease: FakePremisesLeaseRepository(),
        rooms: FakeRoomRentalRepository(),
      ),
      valuations: FakeAssetValuationRepository(),
      commitments: FakeLeaseCommitmentRepository(),
    ),
  );
}

/// The number of the customer [id], who has a billing record only: the server numbers customers and members in one row, so
/// the Demo counts them on after its last member, written as the members' numbers are ("M-0008", then "M-0009").
String _customerNumber(FakeWorkspaceRepository workspaces, Iterable<String> customers, String id) {
  var (last, prefix, width) = (0, '', 0);
  for (final m in [workspaces.myMember, ...workspaces.otherMembers]) {
    final digits = RegExp(r'\d+$').stringMatch(m.memberNumber) ?? '';
    final count = int.tryParse(digits) ?? 0;
    if (count <= last) continue;
    last = count;
    prefix = m.memberNumber.substring(0, m.memberNumber.length - digits.length);
    width = digits.length;
  }
  final before = customers.takeWhile((c) => c != id).length;
  return '$prefix${'${last + 1 + before}'.padLeft(width, '0')}';
}

/// The joinings of the space [key], over the same members, customers and invoices its pages show.
/// Its classes, courses, passes, drafts of orders, quotes and invoices, its codes and its other addresses go to the record that stays;
/// all else keeps the record it was written with.
DemoRecordJoinings _spaceRecordJoinings(
  DemoFixture fixture,
  DemoSpaceKey key,
  FakeBillingCustomerRepository customers,
  FakeCustomerOrderRepository orders,
  FakeCustomerQuoteRepository quotes,
) {
  final space = fixture.space(key);
  final invoices = space.money.standaloneInvoiceCommands;
  final codes = demoCustomerCodes(fixture, key);
  final addresses = customers.addresses;
  // a code names its customer, who may be a member or have a billing record only
  String nameOf(String workspaceId, String id) =>
      customers.of(workspaceId).where((p) => p.subjectId == id).firstOrNull?.displayName ??
      space.workspaces.memberNames[id] ?? '';
  // the lists of a class name a person as the desk does; the family name in capitals belongs to what is billed
  String listedAs(String workspaceId, String id) {
    final record = customers.of(workspaceId).where((p) => p.subjectId == id).firstOrNull;
    if (record == null || record.draft.company.trim().isNotEmpty) return nameOf(workspaceId, id);
    return '${record.draft.firstName.trim()} ${record.draft.lastName.trim()}'.trim();
  }

  final functions = DemoMoneyFunctions(space.workspaces);
  final into = space.workspaces.joinedInto;
  final book = demoClassesOf(space.money).book;
  customers.isJoined = into.containsKey;
  return DemoRecordJoinings(
    parts: [
      DemoJoinPart(
        kind: 'bookings',
        table: 'session_bookings',
        ahead: (_, id) => book.bookingsAheadOf(id),
        move: (workspaceId, row, to) => book.moveBooking(row, to, listedAs(workspaceId, to)),
        stands: (_, row) => book.bookingStands(row),
      ),
      DemoJoinPart(
        kind: 'courses',
        table: 'session_enrolments',
        ahead: (_, id) => book.courses?.aheadOf(id) ?? const [],
        move: (workspaceId, row, to) => book.courses?.moveEnrolment(row, to, listedAs(workspaceId, to)),
        stands: (_, row) => book.courses?.enrolmentStands(row) ?? '',
      ),
      DemoJoinPart(
        kind: 'passes',
        table: 'session_entitlements',
        ahead: (_, id) => demoDeskHoldingsOf(space.money)?.usablePassesOf(id) ?? const [],
        move: (_, row, to) => demoDeskHoldingsOf(space.money)?.movePass(row, to),
        stands: (_, row) => demoDeskHoldingsOf(space.money)?.passStands(row) ?? '',
      ),
      DemoJoinPart(
        kind: 'order_drafts',
        table: 'customer_orders',
        ahead: orders.draftsOf,
        move: orders.moveDraft,
        stands: orders.draftStands,
      ),
      DemoJoinPart(
        kind: 'quote_drafts',
        table: 'customer_quotes',
        ahead: quotes.draftsOf,
        move: quotes.moveDraft,
        stands: quotes.draftStands,
      ),
      DemoJoinPart(
        kind: 'drafts',
        table: 'standalone_invoice_drafts',
        ahead: (_, id) => invoices.draftsOf(id),
        move: (_, row, to) => invoices.moveDraft(row, to),
        stands: (_, row) => invoices.draftStands(row),
      ),
      DemoJoinPart(
        kind: 'item_codes',
        table: 'customer_item_codes',
        ahead: (_, id) => codes.usedBy(id),
        move: (workspaceId, row, to) => codes.move(row, to, nameOf(workspaceId, to)),
        stands: (_, row) => codes.stands(row),
        twin: (_, row, stays) => codes.hasTwin(row, stays),
      ),
      DemoJoinPart(
        kind: 'addresses',
        table: 'customer_addresses',
        ahead: (workspaceId, id) => [for (final a in addresses.inUse(workspaceId, id)) a.id],
        move: addresses.move,
        stands: addresses.stands,
        twin: addresses.hasTwin,
      ),
      DemoJoinPart(
        kind: 'vat_numbers',
        table: 'customer_vat_numbers',
        ahead: customers.vatNumbers.idsOf,
        move: customers.vatNumbers.move,
        stands: customers.vatNumbers.stands,
        twin: customers.vatNumbers.hasTwin,
      ),
    ],
    refusedBy: (workspaceId, {required stays, required goes}) => [
      if (book.bothBooked(stays, goes)) 'both_booked',
      if (orders.running(workspaceId, goes)) 'order_open',
      // an offer is made to one customer, and only they can take it
      if (quotes.offered(workspaceId, goes)) 'quote_open',
      // whoever teaches here has engagements and fees written for that record
      if (const {demoStudioDaliaMemberId, demoStudioEmilMemberId}.any({stays, goes}.contains)) 'teaches',
      // a role is never handed on by joining; whoever stays keeps theirs
      if (space.roles.assignments.values.any((members) => members.contains(goes))) 'works_here',
    ],
    mark: (workspaceId, goes, stays) {
      if (stays == null) {
        into.remove(goes);
        return;
      }
      into[goes] = stays;
      // a customer is named by their billing record, which no list shows any more: what was written before keeps the name
      if (customers.of(workspaceId).any((p) => p.subjectId == goes)) {
        space.workspaces.memberNames = {...space.workspaces.memberNames, goes: listedAs(workspaceId, goes)};
      }
    },
    billed: (workspaceId, id) => customers.of(workspaceId).any((p) => p.subjectId == id),
    enter: (workspaceId, id, numbers) => demoEnterNumbers(space.workspaces, customers, workspaceId, id, numbers),
    me: space.workspaces.myMember.id,
    now: () => fixture.seededAt,
    // both rights are needed, so each is asked for by itself
    guard: (id) {
      functions
        ..require(WorkspaceFeature.billingCustomers, id, oneOf: const [WorkspacePermission.manageBillingCustomers])
        ..require(WorkspaceFeature.billingCustomers, id, oneOf: const [WorkspacePermission.manageMembers]);
    },
    recordOf: (workspaceId, id) {
      final member = [space.workspaces.myMember, ...space.workspaces.otherMembers].where((m) => m.id == id).firstOrNull;
      final party = customers.of(workspaceId).where((p) => p.subjectId == id).firstOrNull;
      if (member == null && party == null) return null;
      return (
        number: member?.memberNumber ??
            _customerNumber(space.workspaces, customers.of(workspaceId).map((p) => p.subjectId), id),
        fields: demoJoinFields(party?.draft, space.workspaces.keptFields(id)),
        moves: const {},
        pastClasses: book.pastClassesOf(id),
        invoices: space.money.invoices.where((i) => i.memberId == id).length,
        hasLogin: member?.userId.isNotEmpty ?? false,
        isMember: member != null && !space.workspaces.hasLeft(id),
      );
    },
  );
}
