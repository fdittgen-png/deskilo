// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desks of records the matrix walks, each built with the longest it has to hold: an amount of 1,234,567.89, a name of
// 60 letters, a document with its full number, and the states that say most.
import 'package:deskilo/app/desk_members/members_desk.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/time/calendar_days.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart' show CustomerLine;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/fee_band.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_status.dart';
import 'package:deskilo/features/money/domain/supplier_balance.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/presentation/orders/order_backlog_view.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_quotes_screen.dart';
import 'package:deskilo/features/money/presentation/screens/invoice_register_screen.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_approvals_screen.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_orders_desk.dart';
import 'package:deskilo/features/money/presentation/screens/purchases_desk.dart';
import 'package:deskilo/features/money/presentation/screens/suppliers_desk.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_balance_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier, SupplierStatus;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../demo_money.dart';
import '../mock_providers.dart';
import '../pump_app.dart';
import '../records_desk.dart';
import '../replacing_overrides.dart';

/// Builds [page] at its address as the app does, in the language [locale], which also writes its figures and dates.
Future<void> _pump(
  WidgetTester tester,
  Locale locale,
  Widget page, {
  List<Override> overrides = const [],
  DemoMoney? money,
  FakeWorkspaceRepository? workspace,
}) async {
  SharedPreferences.setMockInitialValues({});
  final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => page)]);
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    locale: locale,
    size: const Size(1280, 1600),
    overrides: replacingOverrides(standardTestOverrides(money: money, workspace: workspace, pinFormats: false), [
      myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      ...overrides,
    ]),
  );
  await tester.pumpAndSettle();
}

final DateTime _day = DateTime(2026, 9, 28);

/// The invoices ever issued: one of this month, one partly paid whose rest was cancelled, one voided, one not verified.
Future<void> _register(WidgetTester tester, Locale locale) async {
  final money = DemoMoney();
  const members = ['member-1', 'member-2', 'member-3', 'member-4'];
  for (final member in members) {
    await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: member, period: kTestPeriod);
  }
  for (final (i, invoice) in [...money.invoices].indexed) {
    money.invoices[i] = invoice.copyWith(
      number: 'F-2026-0012$i',
      totalCents: deskAmount,
      issuedAt: _day,
      memberName: deskName,
    );
  }
  money.invoiceMatchesStore[money.invoices[1].id] = InvoiceMatch(
    invoiceId: money.invoices[1].id,
    paidCents: 100,
    resolution: MatchResolution.underAccepted.wire,
    matchedAt: kTestNow,
    writeoffAt: kTestNow,
  );
  money.integrity[money.invoices[2].id] = 'altered';
  await _pump(
    tester,
    locale,
    const InvoiceRegisterScreen(),
    money: money,
    workspace: FakeWorkspaceRepository.withWorkspace()..memberNames = {for (final m in members) m: deskName},
  );
}

Receivable _owed(String id, ReceivableStage stage, {int reminders = 0, int open = deskAmount, int paid = 0}) => Receivable(
  invoiceId: id,
  customerId: 'customer-$id',
  customerName: deskName,
  number: 'F-2026-$id',
  currency: 'EUR',
  totalMinor: deskAmount,
  openMinor: open,
  paidMinor: paid,
  issuedOn: DateTime(2026, 8, 24),
  dueOn: DateTime(2026, 9, 18),
  paidOn: open == 0 ? _day : null,
  stage: stage,
  remindersSent: reminders,
);

/// The invoicing home; by customer as it opens, or each invoice ([byInvoice]).
Future<void> _invoicing(WidgetTester tester, Locale locale, {required bool byInvoice}) async {
  await _pump(
    tester,
    locale,
    Scaffold(
      body: InvoicingHome(
        data: InvoicingHomeData(
          receivables: [
            _owed('00121', ReceivableStage.open, reminders: 2),
            _owed('00122', ReceivableStage.partlyPaid, open: deskAmount - 100, paid: 100),
            _owed('00123', ReceivableStage.open),
          ],
          today: _day,
          month: '',
          currency: 'EUR',
          mode: ReminderMode.byHand,
        ),
        actions: InvoicingHomeActions(
          onOpenInvoice: (_) {},
          onOpenCustomer: (_) {},
          onCustomerAction: (_, _) {},
          onTodo: (_) {},
          onRetry: (_) {},
          onNewInvoice: () {},
        ),
      ),
    ),
  );
  if (!byInvoice) return;
  final views = find.descendant(of: find.byKey(const ValueKey('invoicing-view')), matching: find.byType(Text));
  await tester.tap(views.last);
  await tester.pumpAndSettle();
}

const _suppliers = [
  Supplier(id: 'supplier-1', number: '100023', name: deskName),
  Supplier(id: 'supplier-2', number: '100024', name: 'Ada', status: SupplierStatus.archived),
];

PurchaseSummary _bill(String id, PurchaseState state) => PurchaseSummary(
  id: id,
  kind: PurchaseKind.bill,
  state: state,
  category: 'Fournitures et petit équipement',
  reference: 'RE-2026-09-$id',
  currency: 'EUR',
  grossCents: deskAmount,
  netCents: deskAmount - 20576131,
  taxCents: 20576131,
  originalDate: _day,
  supplierId: 'supplier-1',
);

final _bills = [_bill('00041', PurchaseState.approved), _bill('00042', PurchaseState.pending), _bill('00043', PurchaseState.draft)];

final _purchasing = [
  purchasesProvider.overrideWith((ref, _) async => _bills),
  payablesProvider.overrideWith(
    (ref, _) async => [
      PayableRow(
        purchase: _bills.first,
        obligation: PurchaseObligation(
          id: 'owed',
          purchaseId: _bills.first.id,
          creditorKind: CreditorKind.supplier,
          creditorId: 'supplier-1',
          amountCents: deskAmount,
          currency: 'EUR',
          appliedCents: 0,
          remainingCents: deskAmount,
          dueOn: _day,
        ),
      ),
    ],
  ),
  suppliersProvider.overrideWith((ref, _) async => _suppliers),
  supplierBalancesProvider.overrideWith(
    (ref, _) async => const [
      SupplierBalance(supplierId: 'supplier-1', currency: 'EUR', remainingCents: deskAmount, heldCents: 0),
      SupplierBalance(supplierId: 'supplier-1', currency: 'CHF', remainingCents: deskAmount, heldCents: 0),
    ],
  ),
];

Future<void> _purchases(WidgetTester tester, Locale locale) => _pump(
  tester,
  locale,
  const Scaffold(body: PurchasesDesk(workspaceId: 'ws-1', held: {}, doors: [])),
  overrides: _purchasing,
);

Future<void> _supplierList(WidgetTester tester, Locale locale) => _pump(
  tester,
  locale,
  const Scaffold(body: SuppliersDesk(view: SuppliersView(workspaceId: 'ws-1'), held: {}, canOpen: true)),
  overrides: _purchasing,
);

Future<void> _approvals(WidgetTester tester, Locale locale) => _pump(
  tester,
  locale,
  const Scaffold(body: PurchaseApprovalsView(workspaceId: 'ws-1')),
  overrides: [
    ..._purchasing,
    purchaseApprovalPageProvider.overrideWith(
      (ref, _) async => PurchaseApprovalPage(rows: [_bills[1]], count: 1, version: 'v'),
    ),
  ],
);

Future<void> _purchaseOrders(WidgetTester tester, Locale locale) => _pump(
  tester,
  locale,
  const Scaffold(body: PurchaseOrdersDesk(workspaceId: 'ws-1')),
  overrides: [
    purchaseOrderRepositoryProvider.overrideWithValue(
      FakePurchaseOrderRepository(suppliers: () => _suppliers, services: () => const [], now: () => _day),
    ),
    purchaseOrdersProvider.overrideWith(
      (ref, _) async => [
        for (final (i, state) in const [
          PurchaseOrderState.draft,
          PurchaseOrderState.sent,
          PurchaseOrderState.partlyReceived,
          PurchaseOrderState.closed,
        ].indexed)
          PurchaseOrder(
            id: 'order-$i',
            reference: '2026-000$i',
            documentNumber: state == PurchaseOrderState.draft ? null : 'CF-2026-0000$i',
            supplierId: 'supplier-1',
            supplierName: deskName,
            state: state,
            currency: 'EUR',
            revision: 1,
            expectedOn: _day,
            lines: [PurchaseOrderLine(lineNo: 1, description: 'Poutres', quantity: 1, unitPriceCents: deskAmount)],
          ),
      ],
    ),
  ],
);

const _line = StandaloneLine(
  lineId: 'line-1',
  description: 'Poutres en chêne massif pour la charpente de la halle',
  quantity: '1',
  unitCode: 'hour',
  unitLabel: 'h',
  unEceCode: 'HUR',
  unitPrice: '1234567.89',
);

/// What a sales desk reads: its one customer.
List<Override> _sales() => [
  billingCustomerRepositoryProvider.overrideWithValue(
    FakeBillingCustomerRepository()..seed(
      'ws-1',
      const BillingParty(
        subjectId: 'c-1',
        revision: 1,
        capacity: 'business',
        draft: BillingPartyDraft(company: deskName, city: 'Pezenas', countryCode: 'FR'),
      ),
    ),
  ),
  billingCustomersReadableProvider.overrideWithValue(true),
];

Future<void> _orders(WidgetTester tester, Locale locale) => _pump(
  tester,
  locale,
  const CustomerOrdersScreen(),
  overrides: [
    ..._sales(),
    customerOrderRepositoryProvider.overrideWithValue(
      FakeCustomerOrderRepository(clock: () => _day, vatPercent: 0)
        ..seedConfirmed('ws-1', subjectId: 'c-1', lines: const [_line], orderedOn: _day)
        ..seedDraft('ws-1', subjectId: 'c-1', lines: const [_line], orderedOn: _day),
    ),
  ],
);

/// What is left to deliver, in the place of the orders on their page.
Future<void> _backlog(WidgetTester tester, Locale locale) => _pump(
  tester,
  locale,
  const Scaffold(body: OrderBacklogView(workspaceId: 'ws-1', names: {'c-1': deskName})),
  overrides: [
    orderBacklogProvider.overrideWith(
      (ref, _) async => [
        OrderBacklogLine(
          orderId: 'order-1',
          reference: 'ORD-2026-00012',
          subjectId: 'c-1',
          description: _line.description,
          unitLabel: 'pièces',
          requestedOn: _day,
          line: OrderDeliveryLine(
            lineId: 'line-1',
            ordered: ExactQuantity.parse('1234567.89'),
            delivered: ExactQuantity.zero,
            left: ExactQuantity.parse('1234567.89'),
          ),
        ),
      ],
    ),
  ],
);

Future<void> _quotes(WidgetTester tester, Locale locale) => _pump(
  tester,
  locale,
  const CustomerQuotesScreen(),
  overrides: [
    ..._sales(),
    customerQuoteRepositoryProvider.overrideWithValue(
      FakeCustomerQuoteRepository(clock: () => _day, vatPercent: 0)
        ..seedSent(
          'ws-1',
          subjectId: 'c-1',
          lines: const [_line],
          issuedOn: addCalendarDays(_day, -50),
          validUntil: addCalendarDays(_day, -20),
        )
        ..seedDraft('ws-1', subjectId: 'c-1', lines: const [_line], issuedOn: _day, validUntil: addCalendarDays(_day, 30)),
    ),
  ],
);

Member _member(String id, MemberStatus status) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: 'user-$id',
  isAdmin: false,
  isOwner: false,
  status: status,
  subscriptionPct: 50,
);

Future<void> _members(WidgetTester tester, Locale locale) => _pump(
  tester,
  locale,
  const Scaffold(body: MembersDesk()),
  workspace: FakeWorkspaceRepository.withWorkspace()
    ..otherMembers.addAll([_member('member-2', MemberStatus.active), _member('member-3', MemberStatus.pending)])
    ..memberNames = {'member-1': 'Flo', 'member-2': deskName, 'member-3': 'Ana Lima'},
  overrides: [
    feeBandsProvider.overrideWith(
      (ref) async => const [
        FeeBand(id: 'band', workspaceId: 'ws-1', fromPct: 0, toPct: 100, feeCents: deskAmount, overageFeeCents: 0),
      ],
    ),
    invoicingReceivablesProvider.overrideWithValue([
      for (final (i, r) in [_owed('00124', ReceivableStage.open)].indexed)
        Receivable(
          invoiceId: r.invoiceId,
          customerId: 'member-${i + 2}',
          customerName: r.customerName,
          number: r.number,
          currency: r.currency,
          totalMinor: r.totalMinor,
          openMinor: r.openMinor,
          issuedOn: r.issuedOn,
          dueOn: r.dueOn,
          stage: r.stage,
        ),
    ]),
  ],
);

const invoiceRegisterDesk = RecordsDesk<Invoice>(_register);
final invoicingDesk = RecordsDesk<Receivable>((t, locale) => _invoicing(t, locale, byInvoice: true));
final invoicingCustomersDesk = RecordsDesk<CustomerLine>((t, locale) => _invoicing(t, locale, byInvoice: false));
const purchasesDesk = RecordsDesk<({PurchaseSummary doc, String supplier, int? open, BillState state})>(_purchases);
const purchaseOrdersDesk = RecordsDesk<PurchaseOrder>(_purchaseOrders);
const purchaseApprovalsDesk = RecordsDesk<PurchaseSummary>(_approvals);
const salesOrdersDesk = RecordsDesk<CustomerOrderRow>(_orders);
const orderBacklogDesk = RecordsDesk<OrderBacklogLine>(_backlog);
const quotesDesk = RecordsDesk<CustomerQuoteRow>(_quotes);
const suppliersDesk = RecordsDesk<Supplier>(_supplierList);
const membersDesk = RecordsDesk<Member>(_members);
