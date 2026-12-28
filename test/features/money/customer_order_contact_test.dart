// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The person to talk to at a customer, as the issuer meets it. The customer's
// record keeps its contacts while sales orders are on: added, made the
// preferred one, retired, erased. The order editor suggests the customer's
// contacts, then the persons the published card of the business the customer
// is shows, and keeps a person typed by hand, which it offers to save as a
// contact. The order confirmation is shared to the contact's address first.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/application/customer_contact_commands.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_contact.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/order_report.dart';
import 'package:deskilo/features/money/presentation/orders/order_header_fields.dart';
import 'package:deskilo/features/money/presentation/report_actions.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/customer_contact_erase_dialog.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_contact_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _ws = 'ws';

/// Atelier Lumi, a business customer.
const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR', email: 'office@lumi.test'),
);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The overrides of a business with sales orders [on] where the person manages the customers and issues invoices.
List<Override> _overrides(InMemoryCustomerContacts contacts, FakeBillingCustomerRepository customers, {bool on = true}) => [
  ...standardTestOverrides(customerContacts: contacts),
  billingCustomerRepositoryProvider.overrideWithValue(customers),
  myPermissionsProvider.overrideWithValue(const {
    WorkspacePermission.issueInvoices,
    WorkspacePermission.viewFinances,
    WorkspacePermission.manageBillingCustomers,
  }),
  enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.standaloneInvoicing, if (on) WorkspaceFeature.salesOrders}),
];

/// The id of the business the test app opens on.
String _workspaceOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(currentWorkspaceProvider).value!.id;

/// The order's header fields of a new order of Atelier Lumi in the current business, holding what the fields hand
/// back in [header].
class _HeaderHost extends ConsumerStatefulWidget {
  const _HeaderHost();

  @override
  ConsumerState<_HeaderHost> createState() => _HeaderHostState();
}

class _HeaderHostState extends ConsumerState<_HeaderHost> {
  CustomerOrderHeader header = const CustomerOrderHeader();

  @override
  Widget build(BuildContext context) {
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    return Scaffold(
      body: workspaceId == null
          ? const SizedBox.shrink()
          : ListView(
              children: [
                OrderHeaderFields(
                  header: header,
                  locked: false,
                  scope: (workspaceId: workspaceId, subjectId: 'c-1', orderId: null, typeFixed: false, termRefused: null),
                  onChanged: (h) => setState(() => header = h),
                ),
              ],
            ),
    );
  }
}

/// Opens the header fields over [contacts] and answers the business's id.
Future<String> _openHeader(WidgetTester tester, InMemoryCustomerContacts contacts) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(tester, const _HeaderHost(), overrides: _overrides(contacts, FakeBillingCustomerRepository()));
  await _settle(tester);
  return _workspaceOf(tester);
}

/// Reads the suggestions of Atelier Lumi again, after the test changed what the fake holds.
Future<void> _reread(WidgetTester tester, String workspaceId) async {
  ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
      .invalidate(orderContactSuggestionsProvider((workspaceId: workspaceId, subjectId: 'c-1')));
  await _settle(tester);
}

void main() {
  test('the header reads and writes the contact by its key; null writes none', () {
    const header = CustomerOrderHeader({
      'contact': {'contact_id': 'k-1', 'name': 'Ines Garnier', 'email': 'ines@lumi.test', 'phone': ''},
    });
    expect(header.contact?.name, 'Ines Garnier');
    expect(header.contact?.contactId, 'k-1');
    expect(header.withContact(null).toWire(), containsPair('contact', null));
    expect(header.withContact(null).contact, isNull);
    const typed = OrderContact(name: 'Marc Dubois', email: 'marc@lumi.test');
    expect(const CustomerOrderHeader().withContact(typed).toWire()['contact'],
        {'contact_id': null, 'name': 'Marc Dubois', 'email': 'marc@lumi.test', 'phone': ''});
    expect(const CustomerOrderHeader({'contact': 'Marc'}).contact, isNull, reason: 'no shape of ours');
  });

  test('a suggestion reads a contact and a card, and makes the copy an order holds', () {
    final contact = OrderContactSuggestion.fromJson(const {
      'source': 'contact', 'contact_id': 'k-1', 'name': 'Ines Garnier', 'function': 'Buyer',
      'email': 'ines@lumi.test', 'phone': '+33 4', 'preferred': true,
    });
    expect((contact.source, contact.preferred), (OrderContactSource.contact, true));
    expect(contact.toOrderContact().toWire(),
        {'contact_id': 'k-1', 'name': 'Ines Garnier', 'email': 'ines@lumi.test', 'phone': '+33 4'});
    final card = OrderContactSuggestion.fromJson(const {'source': 'card', 'name': 'Lena Berg'});
    expect((card.source, card.contactId, card.email), (OrderContactSource.card, null, ''));
  });

  test('contacts are saved, one preferred, a retired one no longer suggested, an erased one gone', () async {
    final repo = InMemoryCustomerContacts();
    final commands = CustomerContactCommands(repo);
    final ines = await commands.save(_ws, const CustomerContactDraft(subjectId: 'c-1', name: 'Ines', preferred: true));
    final paul = await commands.save(_ws, const CustomerContactDraft(subjectId: 'c-1', name: 'Paul', email: 'p@l.test'));
    expect((ines.problem, paul.problem), (null, null));
    expect([for (final s in await commands.suggestions(_ws, 'c-1')) s.name], ['Ines', 'Paul']);
    expect(await commands.setRetired(_ws, ines.saved!.id, retired: true), isNull);
    expect([for (final s in await commands.suggestions(_ws, 'c-1')) s.name], ['Paul']);
    expect((await commands.contacts(_ws, 'c-1')).firstWhere((c) => c.name == 'Ines').preferred, isFalse);
    expect(await commands.erase(_ws, paul.saved!.id), isNull);
    expect([for (final c in await commands.contacts(_ws, 'c-1')) c.name], ['Ines']);
    expect((await commands.save(_ws, const CustomerContactDraft(subjectId: 'c-1', name: ' '))).problem,
        CustomerContactProblem.nameRequired);
    expect((await commands.save(_ws, const CustomerContactDraft(subjectId: 'c-1', name: 'Lea', email: 'nope'))).problem,
        CustomerContactProblem.emailInvalid);
  });

  test('the confirmation is shared to the contact\'s address first, else the customer\'s', () {
    const contact = CustomerOrderHeader({
      'contact': {'contact_id': null, 'name': 'Ines', 'email': 'ines@lumi.test', 'phone': ''},
    });
    expect(orderShareAddress(contact, customerEmail: 'office@lumi.test'), 'ines@lumi.test');
    expect(orderShareAddress(const CustomerOrderHeader(), customerEmail: 'office@lumi.test'), 'office@lumi.test');
    expect(orderShareAddress(const CustomerOrderHeader(), customerEmail: ' '), isNull);
  });

  testWidgets('the customer record lists its contacts and adds one while sales orders are on', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final contacts = InMemoryCustomerContacts();
    final customers = FakeBillingCustomerRepository();
    await pumpApp(tester, const BillingCustomersScreen(), overrides: _overrides(contacts, customers));
    await _settle(tester);
    final ws = _workspaceOf(tester);
    customers.seed(ws, _lumi);
    await CustomerContactCommands(contacts).save(ws, const CustomerContactDraft(subjectId: 'c-1', name: 'Ines Garnier'));
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(billingCustomersProvider(ws));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-1')));
    await _settle(tester);
    final section = find.byKey(const ValueKey('customer-contacts'));
    await tester.ensureVisible(section);
    expect(find.descendant(of: section, matching: find.text('Ines Garnier')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('customer-contact-add')));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('customer-contact-name')), 'Paul Roux');
    await tester.enterText(find.byKey(const ValueKey('customer-contact-email')), 'paul@lumi.test');
    await tester.tap(find.byKey(const ValueKey('customer-contact-save')));
    await _settle(tester);
    expect([for (final c in await contacts.contacts(ws, 'c-1')) c.name], containsAll(['Ines Garnier', 'Paul Roux']));
    expect(find.text('Paul Roux'), findsOneWidget);
  });

  testWidgets('a contact is erased from the record only once the person confirms', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final contacts = InMemoryCustomerContacts();
    final customers = FakeBillingCustomerRepository();
    await pumpApp(tester, const BillingCustomersScreen(), overrides: _overrides(contacts, customers));
    await _settle(tester);
    final ws = _workspaceOf(tester);
    customers.seed(ws, _lumi);
    final saved = await CustomerContactCommands(contacts)
        .save(ws, const CustomerContactDraft(subjectId: 'c-1', name: 'Ines Garnier'));
    final id = saved.saved!.id;
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(billingCustomersProvider(ws));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-1')));
    await _settle(tester);
    final erase = find.byKey(ValueKey('customer-contact-erase-$id'));
    await tester.ensureVisible(erase);
    await tester.tap(erase);
    await _settle(tester);
    expect(find.text(_en.customerContactEraseAsk('Ines Garnier')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('customer-contact-erase-keep')));
    await _settle(tester);
    expect(await contacts.contacts(ws, 'c-1'), hasLength(1));
    await tester.tap(erase);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('customer-contact-erase-confirm')));
    await _settle(tester);
    expect(await contacts.contacts(ws, 'c-1'), isEmpty);
    expect(find.byKey(const ValueKey('customer-contacts-none')), findsOneWidget);
  });

  testWidgets('the erase question answers false when the person keeps the contact', (tester) async {
    bool? answer;
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => answer = await askCustomerContactErase(context, 'Paul Roux'),
          child: const Text('ask'),
        ),
      ),
    );
    await tester.tap(find.text('ask'));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('customer-contact-erase-keep')));
    await _settle(tester);
    expect(answer, isFalse);
  });

  testWidgets('with sales orders off the record keeps no contacts', (tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final customers = FakeBillingCustomerRepository();
    await pumpApp(tester, const BillingCustomersScreen(),
        overrides: _overrides(InMemoryCustomerContacts(), customers, on: false));
    await _settle(tester);
    final ws = _workspaceOf(tester);
    customers.seed(ws, _lumi);
    ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(billingCustomersProvider(ws));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-1')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('customer-contacts')), findsNothing);
  });

  testWidgets('the order lists the suggestions and names the one chosen', (tester) async {
    final contacts = InMemoryCustomerContacts();
    final ws = await _openHeader(tester, contacts);
    final ines = await CustomerContactCommands(contacts)
        .save(ws, const CustomerContactDraft(subjectId: 'c-1', name: 'Ines Garnier', email: 'ines@lumi.test'));
    contacts.seedCard(ws, 'c-1', const ['Lena Berg']);
    await _reread(tester, ws);
    final field = find.byKey(const ValueKey('order-contact'));
    await tester.ensureVisible(field);
    await tester.tap(field);
    await _settle(tester);
    expect(find.byKey(ValueKey('order-contact-${ines.saved!.id}')), findsWidgets);
    expect(find.text(_en.orderContactFromCard('Lena Berg')), findsWidgets);
    await tester.tap(find.byKey(ValueKey('order-contact-${ines.saved!.id}')).last);
    await _settle(tester);
    final host = tester.state<_HeaderHostState>(find.byType(_HeaderHost));
    expect(host.header.contact?.toWire(),
        {'contact_id': ines.saved!.id, 'name': 'Ines Garnier', 'email': 'ines@lumi.test', 'phone': ''});
    expect(find.byKey(const ValueKey('order-contact-save-as')), findsNothing, reason: 'a contact already kept');
  });

  testWidgets('a person typed is kept on the order, and Save as contact stores them', (tester) async {
    final contacts = InMemoryCustomerContacts();
    final ws = await _openHeader(tester, contacts);
    final field = find.byKey(const ValueKey('order-contact'));
    await tester.ensureVisible(field);
    await tester.tap(field);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('order-contact-typed')).last);
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('order-contact-name')), 'Marc Dubois');
    await tester.enterText(find.byKey(const ValueKey('order-contact-email')), 'marc@lumi.test');
    await _settle(tester);
    final host = tester.state<_HeaderHostState>(find.byType(_HeaderHost));
    expect(host.header.contact?.toWire(), {'contact_id': null, 'name': 'Marc Dubois', 'email': 'marc@lumi.test', 'phone': ''});
    await tester.ensureVisible(find.byKey(const ValueKey('order-contact-save-as')));
    await tester.tap(find.byKey(const ValueKey('order-contact-save-as')));
    await _settle(tester);
    final saved = (await contacts.contacts(ws, 'c-1')).single;
    expect((saved.name, saved.email), ('Marc Dubois', 'marc@lumi.test'));
    expect(host.header.contact?.contactId, saved.id, reason: 'the order now names the contact it stored');
  });

  testWidgets('the share of a document names the address it is proposed to', (tester) async {
    await pumpApp(
      tester,
      Consumer(
        builder: (context, ref, _) => TextButton(
          onPressed: () => runReportActions(
            context,
            ref,
            keyPrefix: 'order-print',
            shareTo: 'ines@lumi.test',
            document: SheetDocument(file: () async => throw StateError('not built in this test')),
          ),
          child: const Text('print'),
        ),
      ),
      overrides: standardTestOverrides(),
    );
    await tester.tap(find.text('print'));
    await _settle(tester);
    expect(find.byKey(const ValueKey('order-print-share-to')), findsOneWidget);
    expect(find.text(_en.reportShareTo('ines@lumi.test')), findsOneWidget);
  });
}
