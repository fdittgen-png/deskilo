// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The other addresses of a customer, in its record: added, changed, archived and
// taken back, one default for a delivery at most, each refusal in words, a read
// that failed told as such, and none of it for a member or for whoever only reads.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/seed/demo_billing_customer_seed.dart';
import 'package:deskilo/features/money/application/customer_address_commands.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_address.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/customer_address_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/customer_addresses_section.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';
const _lumi = 'c-lumi';
final _en = AppLocalizationsEn();
const _warehouse = CustomerAddress(
  id: 'a-warehouse',
  subjectId: _lumi,
  draft: CustomerAddressDraft(
    label: 'Warehouse',
    recipient: 'Goods in',
    street: '8 quai des Tilleuls',
    postalCode: '34120',
    city: 'Pezenas',
    countryCode: 'FR',
    defaultForDelivery: true,
  ),
);

/// A customer with one address, its default, and a member with a billing identity.
FakeBillingCustomerRepository _seeded() => FakeBillingCustomerRepository()
  ..seed(_ws, const BillingParty(subjectId: _lumi, revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi')))
  ..seed(
    _ws,
    const BillingParty(subjectId: 'm-1', revision: 1, status: 'active', draft: BillingPartyDraft(company: 'Member Studio')),
  )
  ..addresses.seed(_ws, _warehouse);

/// Lets every answer of the fake arrive and every sheet open or close.
Future<void> _settle(WidgetTester tester) => tester.pumpAndSettle();

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  FakeBillingCustomerRepository repo, {
  Size size = const Size(1440, 1400),
  Set<WorkspacePermission>? permissions,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    page,
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(repo),
      if (permissions != null) myPermissionsProvider.overrideWithValue(permissions),
    ],
  );
  await _settle(tester);
}

/// The addresses of Lumi alone, as its record shows them to whoever manages the customers.
Widget _section() => const Scaffold(
  body: SingleChildScrollView(
    child: CustomerAddressesSection(customer: (workspaceId: _ws, subjectId: _lumi), canManage: true),
  ),
);

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key)).last;
  await tester.ensureVisible(target);
  await _settle(tester);
  await tester.tap(target);
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String key, String text) => tester.enterText(
  find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)),
  text,
);

/// What the customer's addresses are now: their labels in the list's order, the default marked with a star.
Future<List<String>> _labels(FakeBillingCustomerRepository repo) async => [
  for (final a in await repo.addresses.addresses(_ws, _lumi))
    '${a.draft.label}${a.draft.defaultForDelivery ? '*' : ''}${a.archived ? ' (archived)' : ''}',
];

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    testWidgets('on a $name an address is added, its problems said under their fields, and takes the default', (tester) async {
      final repo = _seeded();
      await _pump(tester, _section(), repo, size: size);
      await _tap(tester, 'customer-address-add');
      await _tap(tester, 'customer-address-save');
      expect(find.text(_en.customerAddressLabelInvalid(CustomerAddressLimits.label)), findsOneWidget);
      expect(find.text(_en.customerAddressPlaceMissing), findsOneWidget);
      expect(await _labels(repo), ['Warehouse*']);

      await _type(tester, 'customer-address-label', 'Shop');
      await _type(tester, 'customer-address-street', '2 rue Neuve');
      await _type(tester, 'customer-address-postal-code', '9' * (CustomerAddressLimits.postalCode + 1));
      await _tap(tester, 'customer-address-save');
      expect(find.text(_en.customerAddressTooLong), findsOneWidget);
      await _type(tester, 'customer-address-postal-code', '34200');
      await _type(tester, 'customer-address-city', 'Sete');
      await _tap(tester, 'customer-address-default');
      await _tap(tester, 'customer-address-save');
      expect(await _labels(repo), ['Shop*', 'Warehouse']);
      expect(find.textContaining('2 rue Neuve'), findsOneWidget);
      expect(find.textContaining(_en.customerAddressDefault), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the record of a customer lists its addresses, and an edit keeps what it did not touch', (tester) async {
    final repo = _seeded();
    await _pump(tester, const BillingCustomersScreen(), repo);
    await _tap(tester, 'billing-customer-row-$_lumi');
    expect(find.textContaining('8 quai des Tilleuls'), findsOneWidget);
    await _tap(tester, 'customer-address-a-warehouse');
    await _type(tester, 'customer-address-label', 'Store');
    await _tap(tester, 'customer-address-save');
    final saved = (await repo.addresses.addresses(_ws, _lumi)).single;
    expect(saved.draft.toWire(), {..._warehouse.draft.toWire(), 'label': 'Store'});
    expect(find.text('Store'), findsOneWidget);
  });

  testWidgets('an archived default leaves no default, and is taken back as an ordinary address', (tester) async {
    final repo = _seeded();
    await _pump(tester, _section(), repo);
    await _tap(tester, 'customer-address-archive-a-warehouse');
    expect(await _labels(repo), ['Warehouse (archived)']);
    expect(find.textContaining(_en.billingCustomerArchivedMark), findsOneWidget);
    await _tap(tester, 'customer-address-a-warehouse');
    expect(find.byKey(const ValueKey('customer-address-default')), findsNothing);
    await tester.tapAt(const Offset(5, 5));
    await _settle(tester);
    await _tap(tester, 'customer-address-archive-a-warehouse');
    expect(await _labels(repo), ['Warehouse']);
  });

  testWidgets('an address changed meanwhile is refused in words, the sheet still open', (tester) async {
    final repo = _seeded();
    await _pump(tester, _section(), repo);
    final page = tester.element(find.byType(CustomerAddressesSection));
    showCustomerAddressSheet(page, customer: (workspaceId: _ws, subjectId: _lumi), address: _warehouse).ignore();
    await _settle(tester);
    await repo.addresses.save(_ws, _lumi, _warehouse.draft, existing: _warehouse, requestId: 'elsewhere');
    await _tap(tester, 'customer-address-save');
    expect(find.text(_en.customerAddressStale), findsOneWidget);
    expect(find.byKey(const ValueKey('customer-address-save')), findsOneWidget);
  });

  testWidgets('a save sent again after a lost answer makes one address', (tester) async {
    final repo = _seeded();
    repo.addresses.loseNextAnswer = StateError('lost');
    await _pump(tester, _section(), repo);
    await _tap(tester, 'customer-address-add');
    await _type(tester, 'customer-address-label', 'Shop');
    await _type(tester, 'customer-address-city', 'Sete');
    await _tap(tester, 'customer-address-save');
    expect(find.text(_en.customerAddressSaveFailed), findsOneWidget);
    await _tap(tester, 'customer-address-save');
    expect(await _labels(repo), ['Warehouse*', 'Shop']);
  });

  testWidgets('addresses that could not be read are said, never shown as none, and read again', (tester) async {
    final repo = _seeded()..addresses.failReads = StateError('unreached');
    await _pump(tester, _section(), repo);
    expect(find.byKey(const ValueKey('customer-addresses-none')), findsNothing);
    repo.addresses.failReads = null;
    await _tap(tester, 'customer-addresses-retry');
    expect(find.text('Warehouse'), findsOneWidget);
  });

  testWidgets('whoever only reads the customers reads the addresses and changes none', (tester) async {
    await _pump(tester, const BillingCustomersScreen(), _seeded(), permissions: {WorkspacePermission.viewFinances});
    await _tap(tester, 'billing-customer-row-$_lumi');
    expect(find.text('Warehouse'), findsOneWidget);
    expect(find.byKey(const ValueKey('customer-address-add')), findsNothing);
    expect(find.byKey(const ValueKey('customer-address-archive-a-warehouse')), findsNothing);
    await _tap(tester, 'customer-address-a-warehouse');
    expect(find.byKey(const ValueKey('customer-address-save')), findsNothing);
  });

  testWidgets('the record of a member who has a billing record keeps its other addresses', (tester) async {
    await _pump(tester, const BillingCustomersScreen(), _seeded());
    await _tap(tester, 'billing-customer-row-m-1');
    expect(find.byKey(const ValueKey('billing-customer-record-m-1')), findsOneWidget);
    expect(find.byType(CustomerAddressesSection), findsOneWidget);
  });

  test('each refusal of the server is told by its reason', () async {
    const told = {
      (DkCode.dku14, 'label'): CustomerAddressProblem.labelInvalid,
      (DkCode.dku14, 'street'): CustomerAddressProblem.placeMissing,
      (DkCode.dku14, 'note'): CustomerAddressProblem.tooLong,
      (DkCode.dkx08, null): CustomerAddressProblem.countryUnknown,
      (DkCode.dku15, null): CustomerAddressProblem.unknown,
      (DkCode.dku16, null): CustomerAddressProblem.archived,
      (DkCode.dku05, '2'): CustomerAddressProblem.stale,
      (DkCode.dku04, null): CustomerAddressProblem.customerGone,
      (DkCode.dkn01, null): CustomerAddressProblem.notAllowed,
      (DkCode.dku02, null): CustomerAddressProblem.notAllowed,
      (DkCode.dkg07, null): CustomerAddressProblem.failed,
    };
    for (final MapEntry(key: (code, detail), value: problem) in told.entries) {
      final repo = _seeded();
      repo.addresses.loseNextAnswer = PostgrestException(message: 'refused', code: code, details: detail);
      final commands = CustomerAddressCommands(repo.addresses);
      expect(
        await commands.save(_ws, _lumi, const CustomerAddressDraft(label: 'L', city: 'Sete'), requestId: 'r'),
        problem,
        reason: '$code $detail',
      );
    }
  });

  test('a draft that breaks a rule is not sent, and an unknown customer is refused', () async {
    final repo = _seeded();
    final commands = CustomerAddressCommands(repo.addresses);
    expect(
      await commands.save(_ws, _lumi, const CustomerAddressDraft(label: 'L'), requestId: 'r-1'),
      CustomerAddressProblem.placeMissing,
    );
    expect(
      await commands.save(_ws, 'gone', const CustomerAddressDraft(label: 'L', city: 'Sete'), requestId: 'r-2'),
      CustomerAddressProblem.customerGone,
    );
    expect(await _labels(repo), ['Warehouse*']);
  });

  test('an address is read as the server answers it, a field it does not name yet empty', () {
    final read = CustomerAddress.fromJson({
      ..._warehouse.draft.toWire(),
      'id': 'a',
      'subject_id': _lumi,
      'archived': false,
      'revision': 4,
      'later': 'ignored',
    });
    expect(read.draft.toWire(), _warehouse.draft.toWire());
    expect(read.revision, 4);
    final bare = CustomerAddress.fromJson({'id': 'a', 'subject_id': _lumi, 'revision': 1, 'label': 'L'});
    expect((bare.draft.city, bare.draft.defaultForDelivery, bare.archived), ('', false, false));
  });

  test('one customer of the Demo has a second address, its default for a delivery', () async {
    final demo = seedDemoBillingCustomers(_ws);
    final held = {
      for (final customer in await demo.fetch(_ws))
        customer.displayName: (await demo.addresses.addresses(_ws, customer.subjectId)).length,
    };
    expect(held.values.where((count) => count > 0), [1]);
    expect(held['Atelier Lumi'], 1);
  });
}
