// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The person an order names at its customer and the addresses its goods go to, while the app is filmed: the pages say
// invented words, what the order holds stays as it was chosen or typed, and with filming off everything reads as before.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_contact.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/goods_delivery.dart';
import 'package:deskilo/features/money/presentation/goods_delivery_row.dart';
import 'package:deskilo/features/money/presentation/order_print.dart';
import 'package:deskilo/features/money/presentation/orders/order_contact_field.dart';
import 'package:deskilo/features/money/presentation/orders/order_page_parts.dart';
import 'package:deskilo/features/money/presentation/widgets/customer_address_menu.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/recording_switch.dart';

const _ws = 'ws-1';
const _ines = OrderContact(contactId: 'k-1', name: 'Ines Garnier', email: 'ines@lumi.test', phone: '+33467000001');
const _marc = OrderContact(name: 'Marc Dubois', email: 'marc@lumi.test');
const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  draft: BillingPartyDraft(company: 'Atelier Lumi', street: '1 rue du Port', city: 'Pezenas', countryCode: 'FR',
      email: 'office@lumi.test'),
);

/// What the addresses of the order say, as the server took them: a saved one, and the customer's own on a line.
const Map<String, Object?> _shed = {
  'source': 'saved', 'address_id': 'a-shed', 'label': 'Hangar Lumi', 'recipient': 'Atelier Lumi',
  'street': '9 quai Vieux', 'postal_code': '34300', 'city': 'Agde', 'country_code': 'FR',
};
const _own = {
  'source': 'customer', 'recipient': 'Atelier Lumi', 'street': '1 rue du Port', 'postal_code': '34120',
  'city': 'Pezenas', 'country_code': 'FR',
};
const _handover = {'delivery_mode': 'delivered', 'addresses': {'delivery': _shed}};

/// Every true word of the contact and of the addresses.
const _true = [
  'Ines Garnier', 'ines@lumi.test', '+33467000001', 'Marc Dubois', 'marc@lumi.test', 'Atelier Lumi', '9 quai Vieux',
  '1 rue du Port', 'Agde', 'Pezenas', 'Hangar Lumi',
];

/// The true words the page shows, in small letters or capitals: some countries write the town in capitals.
List<String> _shown() => [
  for (final word in _true)
    if (find.textContaining(RegExp(RegExp.escape(word), caseSensitive: false)).evaluate().isNotEmpty) word,
];

/// A confirmed order of Atelier Lumi for goods that are delivered, one line to another place than the rest.
CustomerOrder _order() => CustomerOrder(
  id: 'o-1',
  subjectId: 'c-1',
  reference: 'ORD-1',
  status: OrderStatus.confirmed,
  revisions: [
    OrderRevision(
      revision: 1,
      confirmed: true,
      draftVersion: 1,
      orderedOn: DateTime(2026, 12),
      requestedOn: null,
      buyerReference: '',
      notes: '',
      lines: [
        for (final (what, to) in [('Beans', null), ('Cups', _own)])
          StandaloneLine(
            description: what, quantity: '5', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '10',
            supply: 'goods', itemId: 'item-$what',
          ).withDeliveryAddress(HandoverAddress.ofLine(to)),
      ],
      totals: null,
      superseded: false,
      header: CustomerOrderHeader({..._handover, 'contact': _ines.toWire()}),
    ),
  ],
);

/// Holds the header the contact field hands back.
class _Host extends StatefulWidget {
  const _Host(this.start);

  final CustomerOrderHeader start;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late CustomerOrderHeader header = widget.start;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: ListView(
      children: [
        OrderContactInput(
          workspaceId: _ws,
          subjectId: 'c-1',
          header: header,
          locked: false,
          onChanged: (h) => setState(() => header = h),
        ),
      ],
    ),
  );
}

/// Opens [page] over a customer with one contact and one person on its card; answers the recording switch.
Future<void Function({required bool on})> _open(WidgetTester tester, Widget page, {bool filming = false}) async {
  final contacts = InMemoryCustomerContacts()..seedCard(_ws, 'c-1', const ['Lena Berg']);
  final recording = recordingSwitch(start: filming);
  await pumpApp(
    tester,
    page,
    size: const Size(900, 1600),
    overrides: [
      ...standardTestOverrides(customerContacts: contacts),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()..seed(_ws, _lumi)),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.manageBillingCustomers}),
      recording.override,
    ],
  );
  await tester.pumpAndSettle();
  final scope = ProviderScope.containerOf(tester.element(find.byWidget(page)));
  return ({required bool on}) => scope.read(recording.filming.notifier).turn(on: on);
}

/// The contact the order in the host holds.
OrderContact? _held(WidgetTester tester) => tester.state<_HostState>(find.byType(_Host)).header.contact;

/// Chooses to type another person and types [name] and [email].
Future<void> _typePerson(WidgetTester tester, {String name = '', String email = ''}) async {
  await tester.tap(find.byKey(const ValueKey('order-contact')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('order-contact-typed')).last);
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('order-contact-name')), name);
  await tester.enterText(find.byKey(const ValueKey('order-contact-email')), email);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the page of an order names its contact and its addresses as before, and invented ones on film', (tester) async {
    final turn = await _open(tester, Scaffold(body: ListView(children: [OrderSummaryCard(workspaceId: _ws, order: _order(), deliveriesOn: true, mayAct: true)])));
    expect(_shown(), containsAll(['Ines Garnier', 'ines@lumi.test', 'Atelier Lumi', '9 quai Vieux', '1 rue du Port']));

    turn(on: true);
    await tester.pumpAndSettle();
    expect(_shown(), isEmpty);
    expect(find.textContaining(recordingName('k-1', 'Ines Garnier')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('document-handover-address'))).data,
      contains(recordingName('c-1', 'Atelier Lumi')),
      reason: 'who takes the goods is the customer, under the name they have everywhere',
    );
  });

  testWidgets('a delivery says where it went in invented words on film', (tester) async {
    final row = GoodsDeliveryRow(
      delivery: GoodsDelivery(id: 'd-1', deliveredAt: DateTime(2026, 12, 3), lines: const {}, handover: _order().shown!.header.handover),
      onPrint: () {},
      onTrack: null,
    );
    final turn = await _open(tester, Scaffold(body: row));
    expect(_shown(), containsAll(['Atelier Lumi', '9 quai Vieux', 'Agde']));
    turn(on: true);
    await tester.pumpAndSettle();
    expect(_shown(), isEmpty);
    expect(find.byKey(const ValueKey('goods-delivery-facts-d-1')), findsOneWidget);
  });

  testWidgets('the menu of the addresses names the one taken in invented words on film', (tester) async {
    final turn = await _open(
      tester,
      Scaffold(
        body: CustomerAddressMenu(
          keyPrefix: 'x',
          label: 'Address',
          workspaceId: _ws,
          subjectId: 'c-1',
          held: _order().shown!.header.handover.delivery,
          onChanged: (_) {},
        ),
      ),
    );
    expect(_shown(), containsAll(['Hangar Lumi', '9 quai Vieux']));
    turn(on: true);
    await tester.pumpAndSettle();
    expect(_shown(), isEmpty);
  });

  testWidgets('a contact chosen on film is offered under an invented name and held under the true one', (tester) async {
    await _open(tester, const _Host(CustomerOrderHeader()), filming: true);
    await tester.tap(find.byKey(const ValueKey('order-contact')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lena Berg'), findsNothing);
    await tester.tap(find.textContaining(recordingName('Lena Berg', 'Lena Berg')).last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Lena Berg'), findsNothing);
    expect(_held(tester)?.name, 'Lena Berg');
  });

  testWidgets('a contact no longer offered is shown under an invented name', (tester) async {
    await _open(tester, _Host(CustomerOrderHeader({'contact': _ines.toWire()})), filming: true);
    expect(_shown(), isEmpty);
    expect(_held(tester)?.toWire(), _ines.toWire());
  });

  testWidgets('a person typed before the recording is hidden, kept and back after it', (tester) async {
    final turn = await _open(tester, _Host(CustomerOrderHeader({'contact': _marc.toWire()})));
    expect(_shown(), ['Marc Dubois', 'marc@lumi.test']);
    turn(on: true);
    await tester.pumpAndSettle();
    expect(_shown(), isEmpty);
    expect(find.byKey(const ValueKey('order-contact-filmed')), findsOneWidget);
    expect(_held(tester)?.toWire(), _marc.toWire());
    turn(on: false);
    await tester.pumpAndSettle();
    expect(_shown(), ['Marc Dubois', 'marc@lumi.test']);
  });

  testWidgets('a person typed during the recording stays in the fields they are typed in', (tester) async {
    await _open(tester, const _Host(CustomerOrderHeader()), filming: true);
    await _typePerson(tester, name: 'Ada Film', email: 'ada@film.test');
    expect(find.text('Ada Film'), findsOneWidget);
    expect((_held(tester)?.name, _held(tester)?.email), ('Ada Film', 'ada@film.test'));
  });

  testWidgets('what was typed during one recording is hidden in the next one', (tester) async {
    final turn = await _open(tester, const _Host(CustomerOrderHeader()), filming: true);
    await _typePerson(tester, name: 'Ada Film');
    expect(find.text('Ada Film'), findsOneWidget);
    turn(on: false);
    await tester.pumpAndSettle();
    turn(on: true);
    await tester.pumpAndSettle();
    expect(find.text('Ada Film'), findsNothing);
    expect(find.byKey(const ValueKey('order-contact-filmed')), findsOneWidget);
    expect(_held(tester)?.name, 'Ada Film');
  });

  testWidgets('an address typed before the recording is hidden without a name too', (tester) async {
    final turn = await _open(tester, const _Host(CustomerOrderHeader()));
    await _typePerson(tester, email: 'marc@lumi.test');
    expect(_shown(), ['marc@lumi.test']);
    turn(on: true);
    await tester.pumpAndSettle();
    expect(_shown(), isEmpty);
    expect(find.byKey(const ValueKey('order-contact-email')), findsNothing);
    turn(on: false);
    await tester.pumpAndSettle();
    expect(_shown(), ['marc@lumi.test']);
  });

  testWidgets('the share of an order says the address it is meant for, an invented one on film', (tester) async {
    late WidgetRef ref;
    final turn = await _open(tester, Consumer(builder: (context, r, _) {
      ref = r;
      return const SizedBox.shrink();
    }));
    final named = CustomerOrderHeader({'contact': _ines.toWire()});
    expect(shownOrderShareAddress(ref, named, _lumi), 'ines@lumi.test');
    expect(shownOrderShareAddress(ref, const CustomerOrderHeader(), _lumi), 'office@lumi.test');
    turn(on: true);
    await tester.pump();
    for (final shown in [shownOrderShareAddress(ref, named, _lumi), shownOrderShareAddress(ref, const CustomerOrderHeader(), _lumi)]) {
      expect(shown, isNotEmpty);
      expect(_true, isNot(contains(shown)));
    }
  });
}
