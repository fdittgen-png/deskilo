// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The contacts of a supplier while the app is being filmed: the pages show invented people, a new order is saved with
// the true address and its document greets the true contact.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/supplier_contact.dart';
import 'package:deskilo/features/money/domain/supplier_item_terms.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_contacts_dialog.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_item_terms_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/recording_switch.dart';
import '../../helpers/screens/purchase_orders_app.dart';

const _contact = SupplierContact(
  id: 'c1',
  supplierId: 'set by the test',
  name: 'Jeanne Vraie',
  roleId: 'ws-1-role-orders',
  email: 'jeanne@vraie.test',
  phone: '+33 6 12 34 56 78',
  note: 'Ask Vraie before noon',
  preferred: true,
);

/// The orders of the demonstration, keeping what an e-mail was sent with.
class _Orders extends FakePurchaseOrderRepository {
  _Orders(FakeSupplierRepository suppliers)
    : super(suppliers: () => suppliers.suppliers, services: () => const <ServiceItem>[], now: () => DateTime(2026, 11, 4));

  /// The mail handed over last.
  PurchaseOrderMail? mailed;

  @override
  Future<PurchaseOrderSend> sendByEmail(String workspaceId, PurchaseOrder order, String attemptId, PurchaseOrderMail mail) {
    mailed = mail;
    return super.sendByEmail(workspaceId, order, attemptId, mail);
  }
}

/// The suppliers of the demonstration, which cannot be read while [failing].
class _Suppliers extends FakeSupplierRepository {
  /// Whether a read fails.
  bool failing = false;

  @override
  Future<List<Supplier>> fetchSuppliers(String workspaceId) async =>
      failing ? throw StateError('the suppliers are not there') : await super.fetchSuppliers(workspaceId);
}

/// A business with one supplier, whose preferred contact is [_contact].
typedef _Business = ({_Orders orders, _Suppliers suppliers, InMemorySupplierContacts contacts, String supplier});

/// Builds the business of a test.
Future<_Business> _business() async {
  final suppliers = _Suppliers();
  final id = await suppliers.save('ws', const SupplierDraft(name: 'Papeterie Vraie'));
  final contacts = InMemorySupplierContacts();
  for (final ws in ['ws', 'ws-1']) {
    contacts.seed(
      ws,
      SupplierContact(
        id: _contact.id,
        supplierId: id,
        name: _contact.name,
        roleId: _contact.roleId,
        email: _contact.email,
        phone: _contact.phone,
        note: _contact.note,
        preferred: true,
      ),
    );
  }
  final orders = _Orders(suppliers)
    ..mail = const PurchaseOrderMailSettings(senderEmail: 'a@b.co', hasApiKey: true, revision: 1);
  return (orders: orders, suppliers: suppliers, contacts: contacts, supplier: id);
}

/// What the invented person the pages show for the contact is made from.
String _key(_Business b) => '${b.supplier}/c1';

/// The app of [b], filmed or not; [recording] is the switch of a test that films only a part of it, [items] what a line
/// may name, whose terms at the supplier are [terms].
List<Override> _overrides(
  _Business b, {
  required bool filming,
  RecordingOverride? recording,
  List<ServiceItem> items = const [],
  Future<SupplierItemTerms?>? terms,
}) => [
  ...standardTestOverrides(supplierContacts: b.contacts),
  (recording ?? recordingSwitch(start: filming)).override,
  myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageBilling}),
  enabledFeaturesSyncProvider.overrideWithValue({
    WorkspaceFeature.purchases,
    WorkspaceFeature.purchaseOrders,
    WorkspaceFeature.supplierContacts,
  }),
  supplierRepositoryProvider.overrideWithValue(b.suppliers),
  purchaseOrderRepositoryProvider.overrideWithValue(b.orders),
  servicesProvider.overrideWith((ref) async => items),
  // the stock knows nothing of the items
  for (final ws in ['ws', 'ws-1'])
    for (final item in items) ...[
      for (final supplier in [null, b.supplier])
        itemOrderUnitsProvider((workspaceId: ws, itemId: item.id, supplierId: supplier)).overrideWith((ref) async => null),
      supplierItemTermsProvider((workspaceId: ws, supplierId: b.supplier, itemId: item.id)).overrideWith((ref) {
        ref.keepAlive(); // the read goes on while no page listens to it
        return terms ?? Future.value();
      }),
    ],
];

/// Lets the reads of a page answer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// A window tall enough for the whole form.
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Opens a new order for the supplier of [b] with one line in it.
Future<void> _startOrder(WidgetTester tester, _Business b, {required bool filming, RecordingOverride? recording}) async {
  _tall(tester);
  await tester.pumpWidget(purchaseOrdersApp(_overrides(b, filming: filming, recording: recording)));
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('purchase-order-new')));
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('purchase-order-supplier')));
  await _settle(tester);
  await tester.tap(find.textContaining(b.suppliers.suppliers.single.number).last);
  await _settle(tester);
  await tester.enterText(find.byKey(const ValueKey('purchase-order-desc-0')), 'Paper towels');
  await tester.enterText(find.byKey(const ValueKey('purchase-order-qty-0')), '5');
  await tester.enterText(find.byKey(const ValueKey('purchase-order-price-0')), '12,50');
  await tester.tap(find.byKey(const ValueKey('purchase-order-vat-0')));
  await _settle(tester);
  await tester.tap(find.textContaining('No VAT').last);
  await _settle(tester);
}

/// The recipient entry of the order's form.
TextField _recipient(WidgetTester tester) => tester.widget<TextField>(
  find.descendant(of: find.byKey(const ValueKey('purchase-order-email')), matching: find.byType(TextField)),
);

/// An item a line of an order may name.
const _towels = ServiceItem(id: 'towels', workspaceId: 'ws', name: 'Towels', priceCents: 1250, active: true);

/// Picks the item [_towels] in the first line of the form that is open.
Future<void> _pickTowels(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('purchase-order-item-0')));
  await tester.tap(find.byKey(const ValueKey('purchase-order-item-0')));
  await _settle(tester);
  await tester.tap(find.text(_towels.name).last);
  await _settle(tester);
}

/// Saves the form that is open.
Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('purchase-order-save')));
  await tester.tap(find.byKey(const ValueKey('purchase-order-save')));
  await _settle(tester);
}

void main() {
  testWidgets('a new order shows the invented contact and is saved with the true address', (tester) async {
    final b = await _business();
    await _startOrder(tester, b, filming: true);
    expect(_recipient(tester).controller!.text, recordingPersonFor(_key(b)).email);
    expect(_recipient(tester).readOnly, isTrue, reason: 'half an invented address would be saved as it stands');
    expect(find.textContaining(recordingPersonFor(_key(b)).fullName), findsOneWidget);
    expect(find.textContaining(RegExp('vraie', caseSensitive: false)), findsNothing);
    await _save(tester);
    expect(b.orders.orders.single.recipientEmail, _contact.email);
    expect(find.textContaining(RegExp('vraie', caseSensitive: false)), findsNothing);
  });

  testWidgets('another supplier without a contact takes the address of the first away', (tester) async {
    final b = await _business();
    await b.suppliers.save('ws', const SupplierDraft(name: 'Autre Vraie'));
    _tall(tester);
    await tester.pumpWidget(purchaseOrdersApp(_overrides(b, filming: true)));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('purchase-order-new')));
    await _settle(tester);
    for (final s in b.suppliers.suppliers) {
      await tester.tap(find.byKey(const ValueKey('purchase-order-supplier')));
      await _settle(tester);
      await tester.tap(find.textContaining(s.number).last);
      await _settle(tester);
    }
    expect(_recipient(tester).controller!.text, isEmpty);
    expect(_recipient(tester).readOnly, isFalse);
    expect(find.textContaining(recordingPersonFor(_key(b)).fullName), findsNothing);
  });

  testWidgets('without filming a new order shows and keeps the true address, which can be changed', (tester) async {
    final b = await _business();
    await _startOrder(tester, b, filming: false);
    expect(_recipient(tester).controller!.text, _contact.email);
    expect(_recipient(tester).readOnly, isFalse);
    await tester.enterText(find.byKey(const ValueKey('purchase-order-email')), 'depot@vraie.test');
    await _save(tester);
    expect(b.orders.orders.single.recipientEmail, 'depot@vraie.test');
  });

  /// Switches filming [on] or off while the form of an order is open.
  Future<void> film(WidgetTester tester, RecordingOverride recording, {required bool on}) async {
    final form = find.byKey(const ValueKey('purchase-order-save'));
    ProviderScope.containerOf(tester.element(form)).read(recording.filming.notifier).turn(on: on);
    await _settle(tester);
  }

  testWidgets('an open order follows filming: the invented contact is shown, the true address is saved', (tester) async {
    final b = await _business();
    final recording = recordingSwitch();
    await _startOrder(tester, b, filming: false, recording: recording);
    expect(_recipient(tester).controller!.text, _contact.email);

    await film(tester, recording, on: true);
    expect(_recipient(tester).controller!.text, recordingPersonFor(_key(b)).email);
    expect(_recipient(tester).readOnly, isTrue);
    expect(find.textContaining(recordingPersonFor(_key(b)).fullName), findsOneWidget);
    expect(find.textContaining(RegExp('vraie', caseSensitive: false)), findsNothing);
    await _save(tester);
    expect(b.orders.orders.single.recipientEmail, _contact.email);
  });

  testWidgets('an open order shows its true contact again when filming ends', (tester) async {
    final b = await _business();
    final recording = recordingSwitch(start: true);
    await _startOrder(tester, b, filming: true, recording: recording);
    await film(tester, recording, on: false);
    expect(_recipient(tester).controller!.text, _contact.email);
    expect(_recipient(tester).readOnly, isFalse);
    expect(find.textContaining(_contact.name), findsOneWidget);
    await _save(tester);
    expect(b.orders.orders.single.recipientEmail, _contact.email);
  });

  testWidgets('an address typed by hand stays when filming starts, beside the invented contact', (tester) async {
    final b = await _business();
    final recording = recordingSwitch();
    await _startOrder(tester, b, filming: false, recording: recording);
    await tester.enterText(find.byKey(const ValueKey('purchase-order-email')), 'depot@example.test');
    await film(tester, recording, on: true);
    expect(_recipient(tester).controller!.text, 'depot@example.test');
    expect(find.textContaining(RegExp('vraie', caseSensitive: false)), findsNothing);
    await _save(tester);
    expect(b.orders.orders.single.recipientEmail, 'depot@example.test');
  });

  testWidgets('an open order hides its suppliers while they cannot be read, and names them when filming ends', (tester) async {
    final b = await _business();
    final recording = recordingSwitch();
    await _startOrder(tester, b, filming: false, recording: recording);
    b.suppliers.failing = true;
    await film(tester, recording, on: true);
    expect(find.textContaining(RegExp('vraie', caseSensitive: false)), findsNothing);
    expect(find.textContaining(b.suppliers.suppliers.single.number), findsWidgets, reason: 'the choice stays');
    expect(_recipient(tester).controller!.text, recordingPersonFor(_key(b)).email, reason: 'read apart from the suppliers');
    b.suppliers.failing = false;
    await film(tester, recording, on: false);
    expect(find.textContaining('Papeterie Vraie'), findsWidgets);
    expect(_recipient(tester).controller!.text, _contact.email);
  });

  for (final (address, shown) in [(_contact.email, true), ('depot@vraie.test', false)]) {
    testWidgets('an open draft to $address hides the address while filming and keeps it when saved', (tester) async {
      final b = await _business();
      final recording = recordingSwitch();
      await b.orders.save(
        'ws',
        'seed',
        PurchaseOrderDraft(
          supplierId: b.supplier,
          recipientEmail: address,
          lines: const [PurchaseOrderLineDraft(description: 'Paper towels', quantity: 12, unitPriceCents: 150)],
        ),
      );
      _tall(tester);
      await tester.pumpWidget(purchaseOrdersApp(_overrides(b, filming: false, recording: recording, items: const [_towels])));
      await _settle(tester);
      final reference = b.orders.orders.single.reference;
      await openOrder(tester, reference);
      await tester.tap(find.byKey(ValueKey('purchase-order-edit-$reference')));
      await _settle(tester);
      expect(_recipient(tester).controller!.text, address);

      await film(tester, recording, on: true);
      // the contact stands in for an address of the contact only
      expect(_recipient(tester).controller!.text, shown ? recordingPersonFor(_key(b)).email : isEmpty);
      expect(_recipient(tester).readOnly, isTrue);
      expect(find.textContaining(RegExp('vraie', caseSensitive: false)), findsNothing);
      // a line that names an item starts from the supplier: the address of the order is not touched by it
      await _pickTowels(tester);
      await tester.enterText(find.byKey(const ValueKey('purchase-order-qty-0')), '7');
      await _save(tester);
      expect(b.orders.orders.single.lines.single.quantity, 7);
      expect(b.orders.orders.single.recipientEmail, address);
    });
  }

  testWidgets('filming that starts while an order reads its supplier shows the invented contact', (tester) async {
    final b = await _business();
    final recording = recordingSwitch();
    final terms = Completer<SupplierItemTerms?>();
    _tall(tester);
    await tester.pumpWidget(
      purchaseOrdersApp(_overrides(b, filming: false, recording: recording, items: const [_towels], terms: terms.future)),
    );
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('purchase-order-new')));
    await _settle(tester);
    await _pickTowels(tester);
    await tester.tap(find.byKey(const ValueKey('purchase-order-supplier')));
    await _settle(tester);
    await tester.tap(find.textContaining(b.suppliers.suppliers.single.number).last);
    await _settle(tester);
    expect(_recipient(tester).controller!.text, isEmpty, reason: 'the supplier is still being read');

    await film(tester, recording, on: true);
    terms.complete(null);
    await _settle(tester);
    expect(_recipient(tester).controller!.text, recordingPersonFor(_key(b)).email);
    expect(_recipient(tester).readOnly, isTrue);
    expect(find.textContaining(RegExp('vraie', caseSensitive: false)), findsNothing);
  });

  testWidgets('the mail of an order greets the true contact while filming', (tester) async {
    final b = await _business();
    await b.orders.save(
      'ws',
      'seed',
      PurchaseOrderDraft(
        supplierId: b.supplier,
        recipientEmail: _contact.email,
        lines: const [PurchaseOrderLineDraft(description: 'Paper towels', quantity: 12, unitPriceCents: 150)],
      ),
    );
    _tall(tester);
    await tester.pumpWidget(purchaseOrdersApp(_overrides(b, filming: true)));
    await _settle(tester);
    final reference = b.orders.orders.single.reference;
    await openOrder(tester, reference);
    await tester.tap(find.byKey(ValueKey('purchase-order-email-$reference')));
    for (var i = 0; i < 100 && b.orders.mailed == null; i++) {
      // the document reads its fonts from the disk, which the clock of the test does not wait for
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await _settle(tester);
    expect(b.orders.mailed!.text, contains(_contact.name));
    expect(b.orders.mailed!.text, isNot(contains(recordingPersonFor(_key(b)).fullName)));
    expect(b.orders.sends.single.recipient, _contact.email);
  });

  testWidgets('the contacts of a supplier are invented and none is opened to change it', (tester) async {
    final b = await _business();
    await tester.pumpWidget(
      ProviderScope(
        overrides: _overrides(b, filming: true),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () => showSupplierContactsDialog(context, 'ws', b.suppliers.suppliers.single),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await _settle(tester);
    final tile = find.byKey(const ValueKey('supplier-contact-c1'));
    final person = recordingPersonFor(_key(b));
    expect(find.descendant(of: tile, matching: find.text(person.fullName)), findsOneWidget);
    expect(find.descendant(of: tile, matching: find.textContaining(person.email)), findsOneWidget);
    for (final real in [_contact.name, _contact.email, _contact.phone]) {
      expect(find.textContaining(real), findsNothing);
    }
    await tester.tap(tile);
    await _settle(tester);
    expect(find.byKey(const ValueKey('supplier-contact-save')), findsNothing);
  });
}
