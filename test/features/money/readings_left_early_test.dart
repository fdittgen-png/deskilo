// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The readings of the money pages go to their end when the person has left their page.
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/accounting_systems_scope.dart';
import 'package:deskilo/features/money/domain/billing_rules_repository.dart';
import 'package:deskilo/features/money/domain/billing_run_overview.dart';
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/business_payables.dart';
import 'package:deskilo/features/money/domain/business_receivables.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/finance_hosts.dart';
import 'package:deskilo/features/money/domain/invoice_commands.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/domain/workspace_status.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/providers/accounting_map_choice_providers.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/billing_run_overview_providers.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/books_page_providers.dart';
import 'package:deskilo/features/money/providers/business_receivables_providers.dart';
import 'package:deskilo/features/money/providers/buyer_identity_provider.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/customer_rentals_providers.dart';
import 'package:deskilo/features/money/providers/customer_statement_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/finance_host_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/rental_charge_providers.dart';
import 'package:deskilo/features/money/providers/supplier_billed_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/features/money/providers/vat_declaration_providers.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../helpers/business_letters.dart' show letterBusiness;
import '../../helpers/left_early.dart';
import '../../helpers/screens/events.dart' show adminMember;
import '../../helpers/test_workspace_context.dart';
import 'till_in_returns_fake.dart';

const _ws = 'ws-1';

/// A server that has nothing to tell about invoices; anything not named here is a mistake of the test.
class _NoInvoiceNews implements InvoiceQueries, InvoiceCommands, CustomerStatementReader {
  @override
  Future<Map<String, List<TaxPointPayment>>> fetchInvoiceInstalments(String workspaceId) async => const {};

  @override
  Future<List<InvoiceCapacity>> paymentInvoiceCapacity({required String workspaceId, required String paymentLedgerId}) async =>
      const [];

  @override
  Future<CustomerStatement> read(String workspaceId, String memberId, DateTime asOf) async =>
      CustomerStatement(memberId: memberId, asOf: asOf);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The rules of a business whose status leaves one member unnamed.
class _UnnamedMember implements BillingRulesRepository {
  @override
  Future<WorkspaceStatus> fetchWorkspaceStatus(String workspaceId, String from, String to) async => WorkspaceStatus(
    from: from,
    to: to,
    currency: 'EUR',
    members: const [StatusMemberRow(memberId: 'member-1', name: '')],
  );

  @override
  Future<BillingRunOverview> fetchRunOverview(String workspaceId) async => BillingRunOverview.none;

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Reads of several businesses, for a person who has none.
class _NoBusinesses implements BusinessReceivablesRepository, BusinessPayablesRepository {
  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An inbox whose every entry was taken over into the purchase p-1 and names an account to ask about.
class _TakenOver implements EInvoiceInboxRepository {
  @override
  Future<LinkedInvoiceEntry> fetchEntry(String documentId) async => const LinkedInvoiceEntry(
    document: _document,
    purchase: (id: 'p-1', number: 'P-1', state: 'draft'),
    account: LinkedAccount.first,
    accounts: [(account: 'FR76', bankCode: '')],
  );

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The document p-1, as whoever decides about it sees it.
class _Approvals implements PurchaseApprovalReads {
  @override
  Future<PurchaseApprovalDetail> detail(String workspaceId, String purchaseId) async =>
      PurchaseApprovalDetail(detail: _billDetail(PurchaseState.pending), canApprove: true, canReject: true);

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A delivered invoice that was taken over into the purchase p-1.
const _document = InboxDocument(
  id: 'd-1',
  number: 'F-1',
  issueDate: '2026-12-01',
  currency: 'EUR',
  supplierName: 'Paper mill',
  grossCents: 1200,
  status: InboxStatus.received,
  purchaseId: 'p-1',
  isDelivered: true,
);

/// The bill p-1 of the supplier s-1, in [state].
PurchaseSummary _bill(PurchaseState state) => PurchaseSummary(
  id: 'p-1',
  kind: PurchaseKind.bill,
  state: state,
  category: '',
  reference: 'F-1',
  currency: 'EUR',
  supplierId: 's-1',
  receivedOn: DateTime(2026, 12),
);

/// The bill p-1 with the received invoice it rests on.
PurchaseDetail _billDetail(PurchaseState state) => PurchaseDetail(
  summary: _bill(state),
  revision: 1,
  lines: const [],
  sources: const [PurchaseSource(kind: 'inbox', id: 'd-1', role: '')],
);

/// The open business, which comes with [answer].
Override _business(Future<void> answer) => currentWorkspaceProvider.overrideWith((ref) async {
  await answer;
  return letterBusiness();
});

/// A business without an invoice; its lists come with [answer] when there is one to wait for.
List<Override> _noInvoices([Future<void>? answer]) => [
  invoicesProvider.overrideWith((ref) async {
    await answer;
    return const [];
  }),
  invoiceMatchesProvider.overrideWith((ref) async {
    await answer;
    return const {};
  }),
  creditNoteRefundsProvider.overrideWith((ref) async => const {}),
  invoiceQueriesProvider.overrideWithValue(_NoInvoiceNews()),
  invoicingBusinessProvider.overrideWithValue((id: _ws, currency: 'EUR', country: 'FR', dayOf: (at) => at)),
];

/// The books of a business without accounts of its own.
final _books = [
  bookProfilesProvider.overrideWith((ref) async => const []),
  bookChartProvider.overrideWith((ref) async => (accounts: const <BookAccount>[], mappings: const <BookMapping>[])),
];

/// A person who sees the finances of a business that records purchases.
final _seesPurchases = [
  enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.purchases, WorkspaceFeature.invoicing}),
  myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewFinances, WorkspacePermission.issueInvoices}),
];

void main() {
  final capacity = paymentCapacityProvider('pay-1');
  leftEarly('what the invoices can take of a payment', capacity, capacity.future, (answer) => [
    ..._noInvoices(answer),
    invoiceCommandsProvider.overrideWithValue(_NoInvoiceNews()),
  ]);

  final statement = customerStatementProvider('member-1');
  leftEarly('the statement of a customer', statement, statement.future, (answer) => [
    ..._noInvoices(answer),
    customerStatementReaderProvider.overrideWithValue(_NoInvoiceNews()),
  ]);

  final choices = accountingMapChoicesProvider((workspaceId: _ws, issuerSiteId: 'site-1'));
  leftEarly('what an accounting map can be picked from', choices, choices.future, (answer) => [
    bookChartProvider.overrideWith((ref) async {
      await answer;
      return (accounts: const <BookAccount>[], mappings: const <BookMapping>[]);
    }),
    vatRatesProvider.overrideWith((ref) async => const []),
    suppliersProvider.overrideWith((ref, workspace) async => const []),
    accountingSystemsScopeProvider.overrideWithValue(
      const AccountingSystemsScope(countryCode: 'FR', issuers: {}, permissions: {}, memberNames: {}),
    ),
  ]);

  final start = bookStartProvider((workspaceId: _ws, today: DateTime(2026, 12, 26)));
  leftEarly('the day the accounts apply from', start, start.future, (answer) => [
    ..._noInvoices(),
    ..._books,
    enabledFeaturesProvider.overrideWith((ref) async {
      await answer;
      return const {WorkspaceFeature.accountingPeriods};
    }),
    bookPeriodsProvider.overrideWith((ref, workspace) async => const BookPeriodsOverview()),
  ]);

  final year = bookYearCheckProvider(_ws);
  leftEarly('the check of the latest year', year, year.future, (answer) => [
    ..._noInvoices(answer),
    ..._books,
    // the year is also that of the last sale at the till
    tillSalesLeftOutReaderProvider.overrideWithValue(FakeTill()),
  ]);

  List<Override> businesses(Future<void> answer) => [
    businessReceivablesRepositoryProvider.overrideWithValue(_NoBusinesses()),
    businessPayablesRepositoryProvider.overrideWithValue(_NoBusinesses()),
    businessInstallationIdProvider.overrideWith((ref) async {
      await answer;
      return 'inst-1';
    }),
  ];
  leftEarly('what my businesses are owed', myBusinessReceivablesProvider, myBusinessReceivablesProvider.future, businesses);
  leftEarly('what my businesses have to pay', myBusinessPayablesProvider, myBusinessPayablesProvider.future, businesses);

  final buyer = buyerIdentityProvider('member-1');
  leftEarly('what a member is billed with', buyer, buyer.future, (answer) => [
    workspaceMembersProvider.overrideWith((ref) async {
      await answer;
      return [adminMember('member-1')];
    }),
    memberProfileOnceProvider.overrideWith((ref, member) async => const Profile(id: 'user-member-1')),
  ]);

  leftEarly('the customers with rentals due', customersWithRentalsDueProvider, customersWithRentalsDueProvider.future, (answer) => [
    _business(answer),
    mayInvoiceRentalsProvider.overrideWithValue(true),
    businessDateOfProvider.overrideWithValue((at) => at),
    rentalsToInvoiceProvider.overrideWith((ref, workspace) async => const []),
  ]);

  for (final filmed in [true, false]) {
    final accounts = purchaseNewAccountsProvider((workspaceId: _ws, purchaseId: 'p-1'));
    leftEarly('the accounts to ask about${filmed ? ' while the app is filmed' : ''}', accounts, accounts.future, (answer) => [
      ..._seesPurchases,
      recordingPrivacyProvider.overrideWithValue(filmed),
      recordedSupplierKeysProvider.overrideWith((ref, workspace) async => const {}),
      recordedSupplierPartiesProvider.overrideWith((ref, workspace) async => const {}),
      eInvoiceInboxRepositoryProvider.overrideWithValue(_TakenOver()),
      purchaseDetailProvider.overrideWith((ref, key) async {
        await answer;
        return _billDetail(PurchaseState.draft);
      }),
    ]);
  }

  final waiting = waitingLinkedInvoicesProvider(_ws);
  leftEarly('the delivered invoices that wait', waiting, waiting.future, (answer) => [
    ..._seesPurchases,
    eInvoiceInboxProvider.overrideWith((ref, workspace) async {
      await answer;
      return [_document];
    }),
    purchasesProvider.overrideWith((ref, workspace) async => [_bill(PurchaseState.draft)]),
  ]);

  final status = workspaceStatusProvider('2026-12', '2026-12');
  leftEarly('the status of the business', status, status.future, (answer) => [
    _business(answer),
    billingRulesRepositoryProvider.overrideWithValue(_UnnamedMember()),
    memberNamesProvider.overrideWith((ref) async => const {'member-1': 'Ana Lopes'}),
  ]);

  final billed = supplierBilledProvider((workspaceId: _ws, supplierId: 's-1'));
  leftEarly('the latest bills of a supplier', billed, billed.future, (answer) => [
    purchasesProvider.overrideWith((ref, workspace) async {
      await answer;
      return [_bill(PurchaseState.approved)];
    }),
    purchaseDetailProvider.overrideWith((ref, key) async => _billDetail(PurchaseState.approved)),
  ]);

  leftEarly('the tax points of today', vatTaxPointsTodayProvider, vatTaxPointsTodayProvider.future, (answer) => [
    _business(answer),
    ..._noInvoices(),
    testReadyWorkspaceContext(),
  ]);

  final boxes = vatReturnBoxesProvider('vat-1');
  leftEarly('the documents behind a return', boxes, boxes.future, (answer) => [
    vatDeclarationsProvider.overrideWith((ref) async {
      await answer;
      return const [];
    }),
    currentWorkspaceProvider.overrideWith((ref) async => letterBusiness()),
    testReadyWorkspaceContext(),
  ]);

  leftEarly('the last run of the invoices', billingRunOverviewProvider, billingRunOverviewProvider.future, (answer) => [
    ..._seesPurchases,
    ..._noInvoices(answer),
    currentWorkspaceProvider.overrideWith((ref) async => letterBusiness()),
    billingRulesRepositoryProvider.overrideWithValue(_UnnamedMember()),
  ]);

  leftEarly('the open days of the month', monthOpenDaysProvider, monthOpenDaysProvider.future, (answer) => [
    openWeekdaysProvider.overrideWith((ref) async {
      await answer;
      return const [1, 2, 3, 4, 5];
    }),
    closureDaysProvider.overrideWith((ref) async => const []),
  ]);

  leftEarly('the reads of my connected hosts', financeHistoryReadsProvider, financeHistoryReadsProvider.future, (answer) => [
    financeReadLimitsProvider.overrideWith((ref) async {
      await answer;
      return const FinanceReadLimits(concurrency: 2, timeout: Duration(seconds: 5));
    }),
  ]);

  final approval = purchaseApprovalDetailProvider((workspaceId: _ws, purchaseId: 'p-1'));
  leftEarly('a document that waits for a decision', approval, approval.future, (answer) => [
    ..._seesPurchases,
    recordingPrivacyProvider.overrideWithValue(false),
    purchaseApprovalPageProvider.overrideWith((ref, key) async {
      await answer;
      return const PurchaseApprovalPage(rows: [], count: 0, version: '');
    }),
    purchaseApprovalAccessProvider.overrideWith((ref, workspace) => true),
    purchaseApprovalReadsProvider.overrideWithValue(_Approvals()),
  ]);
}
