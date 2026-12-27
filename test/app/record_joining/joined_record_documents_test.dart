// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Sophie Martin has two records: b was joined into a. What is printed, listed and filtered for her holds both; a document
// issued to b still finds the address, the capacity and the buyer it was written for.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_statement.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/presentation/customer_statement_period_print.dart';
import 'package:deskilo/features/money/presentation/customer_statement_print.dart';
import 'package:deskilo/features/money/presentation/invoice_mail_address.dart';
import 'package:deskilo/features/money/presentation/report_facts_of.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_archive_tab.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/buyer_identity_provider.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/own_records.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The record [id], joined into the record [into] where that is given.
Member _member(String id, {String? into, String? capacity, String city = ''}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: '',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
  joinedInto: into,
  customerCapacity: capacity,
  managedIdentity: PersonalInfo(firstName: 'Sophie', lastName: 'Martin', street: city.isEmpty ? '' : '1 Rue Haute', city: city),
);

final _members = ownRecordsOf([
  _member('a', capacity: 'consumer', city: 'Lyon'),
  _member('b', into: 'a', capacity: 'business', city: 'Nantes'),
  _member('d'),
]);

/// An invoice of September for the record [memberId], issued to [name].
Invoice _invoice(String id, String memberId, String name, int day) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: memberId,
  number: id.toUpperCase(),
  issuedAt: DateTime.utc(2026, 9, day),
  period: '2026-09',
  title: 'Invoice',
  lines: const [],
  totalCents: 1000,
  currency: 'EUR',
  memberName: name,
  memberAddress: '$name, 1 Rue Haute, Lyon',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
);

final _ofStaying = _invoice('i1', 'a', 'Sophie Martin', 1);
final _ofJoined = _invoice('i2', 'b', 'S. Martin', 20);
final _ofOther = _invoice('i3', 'd', 'Somebody else', 25);

/// A statement and a period with one open invoice each.
class _Statements implements CustomerStatementReader {
  @override
  Future<CustomerStatement> read(String workspaceId, String memberId, DateTime asOf) async => CustomerStatement(
    memberId: memberId,
    asOf: asOf,
    currencies: [
      StatementCurrency(
        currency: 'EUR',
        stillDueCents: 1000,
        unappliedCents: 0,
        balanceCents: 1000,
        lines: [
          StatementLine(
            invoiceId: 'i1', number: 'I1', totalCents: 1000, stillDueCents: 1000, state: StatementLineState.open, issuedAt: DateTime(2026, 9, 2),
          ),
        ],
      ),
    ],
  );

  @override
  Future<CustomerStatementPeriod> period(String workspaceId, String memberId, DateTime from, DateTime to) async =>
      CustomerStatementPeriod(
        memberId: memberId,
        from: from,
        to: to,
        currencies: const [PeriodCurrency(currency: 'EUR', openingCents: 0, closingCents: 1000, movements: [])],
      );
}

/// Opens [child] in a business with the three records and [invoices].
Future<void> _pump(WidgetTester tester, Widget child, {List<Invoice> invoices = const [], List<Object> more = const [], GoRouter? router}) async {
  await pumpApp(
    tester,
    router == null ? child : null,
    router: router,
    size: const Size(900, 1600),
    overrides: [
      ...standardTestOverrides(),
      workspaceMembersProvider.overrideWith((ref) async => _members),
      shownInvoicesReadProvider.overrideWith((ref) async => invoices),
      invoicesProvider.overrideWith((ref) async => invoices),
      customerStatementReaderProvider.overrideWithValue(_Statements()),
      ...more.cast(),
    ],
  );
  await tester.pumpAndSettle();
}

/// Presses a button that runs [print] and opens the quick view with [quick].
Future<void> _print(
  WidgetTester tester,
  List<Invoice> invoices, {
  required Future<void> Function(BuildContext, WidgetRef) print,
  required String quick,
}) async {
  await _pump(
    tester,
    Scaffold(
      body: Consumer(builder: (context, ref, _) {
        ref.watch(currentWorkspaceProvider);
        return TextButton(onPressed: () => print(context, ref), child: const Text('print'));
      }),
    ),
    invoices: invoices,
  );
  await tester.tap(find.text('print'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(quick)));
  await tester.pumpAndSettle();
}

void main() {
  final prints = {
    'statement': (
      quick: 'customer-statement-quick',
      print: (BuildContext c, WidgetRef ref) => CustomerStatementPrint(c, ref).show(workspaceId: 'ws-1', customerId: 'a'),
    ),
    'statement for a period': (
      quick: 'customer-statement-period-quick',
      print: (BuildContext c, WidgetRef ref) => CustomerStatementPeriodPrint(c, ref).printPeriod(
        workspaceId: 'ws-1', customerId: 'a', from: DateTime(2026, 9), to: DateTime(2026, 9, 30),
      ),
    ),
  };
  for (final MapEntry(key: what, value: how) in prints.entries) {
    testWidgets('the $what names the customer as the record that stays was last invoiced', (tester) async {
      await _print(tester, [_ofStaying, _ofJoined, _ofOther], print: how.print, quick: how.quick);
      expect(find.textContaining('Sophie Martin'), findsWidgets);
      expect(find.textContaining('S. Martin'), findsNothing, reason: 'its invoice is newer, but that record is gone');
    });

    testWidgets('the $what names the customer by the joined record while the one that stays has no invoice', (tester) async {
      await _print(tester, [_ofJoined, _ofOther], print: how.print, quick: how.quick);
      expect(find.textContaining('S. Martin'), findsWidgets);
      expect(find.textContaining('Somebody else'), findsNothing);
    });
  }

  testWidgets('the orders of a customer hold those of the joined record', (tester) async {
    final orders = FakeCustomerOrderRepository(clock: () => DateTime(2026, 9, 20));
    final customers = FakeBillingCustomerRepository();
    const goods = StandaloneLine(
      description: 'Linen', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '10',
    );
    for (final (id, first) in const [('a', 'Sophie'), ('b', 'S.'), ('d', 'Lena')]) {
      customers.seed('ws-1', BillingParty(subjectId: id, revision: 1, draft: BillingPartyDraft(firstName: first, lastName: 'Martin')));
      orders.seedDraft('ws-1', subjectId: id, lines: const [goods], orderedOn: DateTime(2026, 9, 3));
    }
    final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const CustomerOrdersScreen(customerId: 'a'))]);
    await _pump(tester, const SizedBox.shrink(), router: router, more: [
      customerOrderRepositoryProvider.overrideWithValue(orders),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
    ]);
    expect(find.text('S. Martin'), findsOneWidget);
    expect(find.text('Lena Martin'), findsNothing);
  });

  testWidgets('the archive filters by one customer, not by two', (tester) async {
    await _pump(
      tester,
      const Scaffold(body: InvoiceArchiveTab(canIssue: false, showMemberNames: true, countryCode: 'FR', isEu: true)),
      invoices: [_ofOther, _ofJoined, _ofStaying],
    );
    AppDropdownField<String?> filter() => tester.widget(find.byKey(const ValueKey('invoice-filter-member')));
    expect([for (final (id, name) in filter().items.skip(1)) (id, name)], unorderedEquals([('a', 'Sophie Martin'), ('d', 'Somebody else')]));
    filter().onChanged!('a');
    await tester.pumpAndSettle();
    expect(find.textContaining('I1'), findsOneWidget);
    expect(find.textContaining('I2'), findsOneWidget, reason: 'the invoice of the joined record');
    expect(find.textContaining('I3'), findsNothing);
  });

  testWidgets('an old invoice of the joined record still finds its address, its capacity and its buyer', (tester) async {
    String? capacity;
    var isMember = false;
    ({String address, String vatId})? buyer;
    await _pump(
      tester,
      Scaffold(
        body: Consumer(builder: (context, ref, _) {
          ref.watch(workspaceMembersProvider);
          capacity = memberCapacityFor(ref, 'b');
          isMember = invoicePrintPeopleOf(ref, _ofJoined).customerIsMember;
          buyer = ref.watch(buyerIdentityProvider('b')).value;
          return InvoiceMailAddress(invoice: _ofJoined, onReturn: () {});
        }),
      ),
      more: [
        billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
      ],
    );
    expect(find.byKey(const ValueKey('invoice-email-address')), findsOneWidget);
    expect(capacity, 'business');
    expect(isMember, isTrue);
    expect(buyer?.address, contains('Nantes'));
  });
}
