// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The moment filming starts with a page open. The page shows a true name; filming is switched on while the server has not
// answered the new read yet, and the name is gone at once. The answer then brings the invented one.
import 'dart:async';

import 'package:deskilo/app/space_rental/rentals_to_come.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/fake_service_fulfilments.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_fulfilment.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/domain/to_pay.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quote_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quotes_screen.dart';
import 'package:deskilo/features/money/presentation/screens/purchases_desk.dart';
import 'package:deskilo/features/money/presentation/screens/service_fulfilment_screen.dart';
import 'package:deskilo/features/money/presentation/screens/service_fulfilments_screen.dart';
import 'package:deskilo/features/money/presentation/screens/suppliers_desk.dart';
import 'package:deskilo/features/money/presentation/standalone/document_customer_field.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_bill_order_field.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_dialogs.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_link_inbox.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_record.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_payables.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/schedule_supplier_field.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/service_fulfilment_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/sessions/presentation/widgets/session_room_hire_customer_card.dart';
import 'package:deskilo/features/sessions/providers/session_room_hire_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';
import '../../helpers/test_workspace_context.dart';

const _ws = 'ws-1';
const _customer = 'Atelier Lumi';
const _supplier = 'Papeterie Vraie';

/// The purchases right the pages ask for by its wire name.
const _held = {'managePurchases'};

/// What a line of every quote and order here sells.
const _line = StandaloneLine(description: 'Mugs', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '10');

/// The server: it answers until [hold], then keeps what is asked waiting until [release].
class _Server {
  Completer<void>? _held;

  void hold() => _held = Completer<void>();
  void release() => _held?.complete();

  /// Waits while the answers are held back.
  Future<void> get turn => _held?.future ?? Future<void>.value();
}

/// One customer, read when the server answers.
class _Customers extends FakeBillingCustomerRepository {
  _Customers(this._server) {
    seed(_ws, const BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: _customer)));
  }

  final _Server _server;

  @override
  Future<List<BillingParty>> fetch(String workspaceId, {bool includeOneTime = false}) async {
    await _server.turn;
    return super.fetch(workspaceId, includeOneTime: includeOneTime);
  }
}

/// One supplier. Every record that names a supplier waits for the links while the app is filmed: they are held back.
class _Suppliers extends FakeSupplierRepository {
  _Suppliers(this._server);

  final _Server _server;

  @override
  Future<List<Supplier>> fetchSuppliers(String workspaceId) async => const [Supplier(id: 's1', number: 'S-1', name: _supplier)];

  @override
  Future<List<SupplierPartyMember>> fetchPartyMembers(String workspaceId) async {
    await _server.turn;
    return const [];
  }
}

const _claim = PurchaseObligation(
  id: 'o1',
  purchaseId: 'p1',
  creditorKind: CreditorKind.supplier,
  creditorId: 's1',
  creditorName: _supplier,
  amountCents: 900,
  currency: 'EUR',
  appliedCents: 0,
  remainingCents: 900,
);

const _bill = PurchaseSummary(
  id: 'p1',
  kind: PurchaseKind.bill,
  state: PurchaseState.approved,
  category: 'Paper',
  reference: 'F-77',
  currency: 'EUR',
  supplierId: 's1',
);

const _detail = PurchaseDetail(
  summary: _bill,
  revision: 1,
  lines: [],
  sources: [],
  obligations: [_claim],
  supplierName: _supplier,
  supplierNumber: 'S-1',
);

/// One bill of the supplier with what is owed for it.
class _Purchases extends Fake implements PurchaseRepository {
  @override
  Future<List<PurchaseSummary>> fetchPurchases(String workspaceId) async => const [_bill];

  @override
  Future<PurchaseDetail> fetchDetail(String workspaceId, String purchaseId) async => _detail;

  @override
  Future<List<PayableRow>> fetchPayables(String workspaceId, {CreditorKind? kind}) async => const [
    PayableRow(obligation: _claim, purchase: _bill),
  ];

  @override
  Future<ToPayPage> fetchToPay(String workspaceId, ToPayQuestion question, {ToPayCursor? after}) async =>
      question.kind == CreditorKind.supplier
      ? const ToPayPage(rows: [PayableRow(obligation: _claim, purchase: _bill)])
      : const ToPayPage(rows: []);
}

/// One received invoice of the supplier.
class _Inbox extends Fake implements EInvoiceInboxRepository {
  @override
  Future<List<InboxDocument>> fetchInbox(String workspaceId) async => const [
    InboxDocument(
      id: 'd1',
      number: 'R-9',
      issueDate: '2026-11-02',
      currency: 'EUR',
      supplierName: _supplier,
      supplierId: 's1',
      grossCents: 900,
      status: InboxStatus.received,
    ),
  ];
}

/// A room rented to the customer.
final _rental = Reservation(
  id: 'r-1',
  workspaceId: _ws,
  officeId: 'o-1',
  memberId: 'c-1',
  startsAt: DateTime.utc(2026, 11, 20, 8),
  endsAt: DateTime.utc(2026, 11, 20, 10),
  status: ReservationStatus.reserved,
  rented: true,
);

/// The name a page writes for a supplier, as the schedules do.
Widget _scheduleName() => Consumer(builder: (_, ref, _) => Text(scheduleSupplierName(ref, _ws, 's1') ?? '-'));

/// A page with a button that opens [dialog].
Widget _opener(void Function(BuildContext context) dialog) => Builder(
  builder: (context) => TextButton(key: const ValueKey('go'), onPressed: () => dialog(context), child: const Text('go')),
);

/// The pages that name the customer.
final _customerPages = <String, Widget Function()>{
  'the quotes': () => const CustomerQuotesScreen(),
  'a quote': () => const CustomerQuoteScreen(quoteId: 'quote-1'),
  'the orders': () => const CustomerOrdersScreen(),
  'an order': () => const CustomerOrderScreen(orderId: 'order-1'),
  'the engagements': () => const ServiceFulfilmentsScreen(),
  'an engagement': () => const ServiceFulfilmentScreen(fulfilmentId: 'fulfilment-1'),
  'the customer of a rental': () => DocumentCustomerField(
    keyPrefix: 'space-rent-out',
    workspaceId: _ws,
    value: 'c-1',
    hint: '',
    fieldKey: 'customer',
    onChanged: (_) {},
    onRecordChanged: () {},
  ),
  'the rentals to come': () => const RentalsToCome(workspaceId: _ws),
  'the customer a teacher is billed as': () =>
      const SessionRoomHireCustomerCard(workspaceId: _ws, practitionerId: 'emil', name: 'Emil Brandt'),
};

/// The pages that name the supplier.
final _supplierPages = <String, Widget Function()>{
  'the purchases': () => const PurchasesDesk(workspaceId: _ws, held: _held, doors: []),
  'the suppliers': () => const SuppliersView(workspaceId: _ws),
  'a supplier': () => const SupplierRecord(workspaceId: _ws, supplierId: 's1', held: _held),
  'a purchase': () => const PurchaseRecord(workspaceId: _ws, purchaseId: 'p1', held: _held),
  'what is owed': () => PurchasePayablesView(workspaceId: _ws, onOpen: (_) {}),
  'a purchase order': () => const PurchaseOrderRecord(orderId: 'po'),
  'the order of a bill': () =>
      PurchaseBillOrderField(workspaceId: _ws, supplierId: 's1', orderId: null, onChanged: (_) {}),
  'the supplier of a schedule': _scheduleName,
  'the choice of a schedule': () => ScheduleSupplierField(workspaceId: _ws, value: 's1', onChanged: (_) {}),
  'a new bill': () => _opener((context) => unawaited(showPurchaseBillDialog(context, _ws))),
  'the invoices a bill can be linked to': () => _opener((context) => unawaited(showLinkInboxDialog(context, _ws, _detail))),
};

void main() {
  /// Opens [page] unfilmed over a business that holds one record of each kind, and answers its server and its switch.
  Future<(_Server, ProviderContainer, RecordingOverride)> open(
    WidgetTester tester,
    Widget Function(String orderId) page, {
    required bool readsCustomers,
  }) async {
    final server = _Server();
    final suppliers = _Suppliers(server);
    final today = DateTime(2026, 11, 4);
    final quotes = FakeCustomerQuoteRepository(clock: () => today)
      ..seedSent(_ws, subjectId: 'c-1', lines: const [_line], issuedOn: today, validUntil: DateTime(2026, 12, 4));
    final orders = FakeCustomerOrderRepository(clock: () => today)
      ..seedConfirmed(_ws, subjectId: 'c-1', lines: const [_line], orderedOn: today);
    final engagements = FakeServiceFulfilmentRepository(
      workspaceId: _ws,
      quotes: quotes,
      invoices: () => const [],
      matches: () => const {},
      hasCustomer: (_) => true,
      actor: () => 'owner',
      clock: () => today,
    );
    await engagements.openDirect(
      _ws,
      requestId: 'seed',
      input: const DirectEngagementInput(subjectId: 'c-1', description: 'Coaching', quantity: '1', unit: 'h'),
    );
    final purchaseOrders = FakePurchaseOrderRepository(
      suppliers: () => const [Supplier(id: 's1', number: 'S-1', name: _supplier)],
      services: () => const <ServiceItem>[],
      now: () => today,
    );
    final draft = await purchaseOrders.save(
      _ws,
      'seed',
      const PurchaseOrderDraft(
        supplierId: 's1',
        lines: [PurchaseOrderLineDraft(description: 'Paper', quantity: 1, unitPriceCents: 150)],
      ),
    );
    // sent: a bill can only charge an order the supplier has
    final order = await purchaseOrders.markSent(_ws, draft.id, draft.revision, 'sent');
    final filming = recordingSwitch();
    // the lists open a record beside themselves, over the address of the page
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => Scaffold(body: page(order.id)))],
    );
    addTearDown(router.dispose);
    await pumpApp(
      tester,
      null,
      router: router,
      size: const Size(1400, 2400),
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
        testReadyWorkspaceContext(),
        filming.override,
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        billingCustomersReadableProvider.overrideWithValue(readsCustomers),
        billingCustomerRepositoryProvider.overrideWithValue(_Customers(server)),
        customerQuoteRepositoryProvider.overrideWithValue(quotes),
        customerOrderRepositoryProvider.overrideWithValue(orders),
        serviceFulfilmentRepositoryProvider.overrideWithValue(engagements),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        purchaseRepositoryProvider.overrideWithValue(_Purchases()),
        purchaseOrderRepositoryProvider.overrideWithValue(purchaseOrders),
        eInvoiceInboxRepositoryProvider.overrideWithValue(_Inbox()),
        rentalsToComeProvider.overrideWith((ref, _) async => [_rental]),
        roomsHiredOutProvider.overrideWithValue(true),
        roomHireCustomersProvider.overrideWith((ref, _) async => const {'emil': 'c-1'}),
      ],
    );
    await tester.pumpAndSettle();
    if (find.byKey(const ValueKey('go')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('go')));
      await tester.pumpAndSettle();
    }
    return (server, ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)), filming);
  }

  /// Everything written, in a closed choice too.
  Finder named(String name) => find.textContaining(name, findRichText: true, skipOffstage: false);

  /// Switches filming on with [page] open and the server silent, then lets it answer.
  Future<void> follows(
    WidgetTester tester,
    Widget Function(String orderId) page,
    String name,
    String invented, {
    required bool readsCustomers,
  }) async {
    final (server, app, filming) = await open(tester, page, readsCustomers: readsCustomers);
    expect(named(name), findsWidgets, reason: 'the page names them before');
    server.hold();
    app.read(filming.filming.notifier).turn(on: true);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(named(name), findsNothing);
    server.release();
    await tester.pumpAndSettle();
    expect(named(name), findsNothing);
    expect(named(invented), findsWidgets);
  }

  for (final MapEntry(key: name, value: page) in _customerPages.entries) {
    testWidgets('$name: the customer', (tester) async {
      await follows(tester, (_) => page(), _customer, recordingName('c-1', _customer), readsCustomers: true);
    });
  }
  for (final MapEntry(key: name, value: page) in _supplierPages.entries) {
    testWidgets('$name: the supplier', (tester) async {
      Widget over(String orderId) => name == 'a purchase order' ? PurchaseOrderRecord(orderId: orderId) : page();
      await follows(tester, over, _supplier, recordingName('s1', _supplier), readsCustomers: false);
    });
  }
}
