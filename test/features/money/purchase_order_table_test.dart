// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A purchase order typed in a table: the supplier, the items and the quantities are enough, unit, price and VAT stand there. Goods
// that are already here are ordered, marked as sent and received in one go; what fails on the way loses nothing and doubles nothing.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/domain/supplier_billed.dart';
import 'package:deskilo/features/money/domain/supplier_item_terms.dart';
import 'package:deskilo/features/money/providers/agreed_articles_provider.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_billed_provider.dart';
import 'package:deskilo/features/money/providers/supplier_item_terms_provider.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/purchase_orders_app.dart';

const _workspace = Workspace(id: 'ws', name: 'Bar', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'x', vatRegime: 'vat_registered');

ServiceItem _item(String id, String name, String rate) =>
    ServiceItem(id: id, workspaceId: 'ws', name: name, priceCents: 900, active: true, vatRateId: rate);

final _items = [_item('beer', 'Beer', 'r-20'), _item('coffee', 'Coffee', 'r-55'), _item('lemon', 'Lemonade', 'r-55'), _item('wine', 'Wine', 'r-20')];

final _today = DateTime(2026, 11, 4);

/// What each item costs at the supplier, in cents.
const _agreed = {'beer': 1000, 'coffee': 2000, 'lemon': 300, 'wine': 700};

/// Orders whose next steps can be made to fail.
class _Orders extends FakePurchaseOrderRepository {
  _Orders(FakeSupplierRepository suppliers) : super(suppliers: _of(suppliers), services: _catalogue, now: _now);

  static List<Supplier> Function() _of(FakeSupplierRepository suppliers) => () => suppliers.suppliers;
  static List<ServiceItem> _catalogue() => _items;
  static DateTime _now() => _today;

  bool failsToSave = false;
  bool failsToSend = false;

  /// What the server says where an order is not marked as sent.
  Object sendRefusal = StateError('refused');

  @override
  Future<PurchaseOrder> save(String workspaceId, String requestId, PurchaseOrderDraft draft) =>
      failsToSave ? Future.error(StateError('refused')) : super.save(workspaceId, requestId, draft);

  @override
  Future<PurchaseOrder> markSent(String workspaceId, String orderId, int expectedRevision, String requestId) =>
      failsToSend ? Future.error(sendRefusal) : super.markSent(workspaceId, orderId, expectedRevision, requestId);
}

/// Pumps the form of a new order in a window of [size]; [remembered] receives the articles written, or refuses them when null.
Future<_Orders> _open(WidgetTester tester, Size size, {List<AgreedArticle>? remembered, SupplierBilled billed = SupplierBilled.none, String country = 'FR'}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final suppliers = FakeSupplierRepository();
  await suppliers.save('ws', SupplierDraft(name: 'Metro', countryCode: country));
  final orders = _Orders(suppliers);
  await tester.pumpWidget(
    purchaseOrdersApp([
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      myMemberProvider.overrideWith((ref) async => null),
      myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases, WorkspacePermission.manageServices}),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
      supplierRepositoryProvider.overrideWithValue(suppliers),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
      purchaseRepositoryProvider.overrideWithValue(FakePurchaseRepository()),
      businessDayProvider.overrideWithValue(_today),
      supplierBilledProvider.overrideWith((ref, key) async => billed),
      servicesProvider.overrideWith((ref) async => _items),
      pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece'), LineUnit(code: 'box')]),
      itemOrderUnitsProvider.overrideWith(
        (ref, key) async => const ItemOrderUnits(units: [LineUnit(code: 'piece'), LineUnit(code: 'box')], defaultUnit: 'box', inventoryUnit: 'piece'),
      ),
      supplierItemTermsProvider.overrideWith(
        (ref, key) async => SupplierItemTerms(purchaseUnit: 'box', netPriceCents: _agreed[key.itemId], priceCurrency: 'EUR'),
      ),
      agreedArticleSaverProvider.overrideWithValue((workspaceId, article, requestId) async {
        if (remembered == null) throw StateError('refused');
        remembered.add(article);
      }),
      vatRatesProvider.overrideWith(
        (ref) async => const [VatRate(id: 'r-20', label: 'Standard', percent: 20), VatRate(id: 'r-55', label: 'Reduced', percent: 5.5)],
      ),
    ]),
  );
  await _settle(tester);
  await tester.tap(find.byKey(const ValueKey('purchase-order-new')));
  await _settle(tester);
  return orders;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await _settle(tester);
}

Future<void> _pick(WidgetTester tester, String key, String option) async {
  await _tap(tester, key);
  await tester.tap(find.textContaining(option).last);
  await _settle(tester);
}

Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.ensureVisible(_key(key));
  await tester.enterText(_key(key), text);
  await tester.pump();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<TextField>(find.descendant(of: _key(key), matching: find.byType(TextField))).controller!.text;

/// Types an order at the supplier: [names] and how many of each.
Future<void> _typeOrder(WidgetTester tester, Map<String, String> names) async {
  await _pick(tester, 'purchase-order-supplier', 'Metro');
  for (final (i, MapEntry(:key, :value)) in names.entries.indexed) {
    if (i > 0) await _tap(tester, 'purchase-order-add-line');
    await _pick(tester, 'purchase-order-item-$i', key);
    await _type(tester, 'purchase-order-qty-$i', value);
  }
}

const _three = {'Beer': '6', 'Coffee': '2', 'Lemonade': '12'};

void main() {
  for (final (name, size) in [('a phone', const Size(390, 844)), ('a desk', const Size(1440, 900))]) {
    testWidgets('on $name the supplier, three items and three quantities are an order', (tester) async {
      final orders = await _open(tester, size, remembered: []);
      await _typeOrder(tester, _three);
      await _tap(tester, 'purchase-order-save');
      expect(tester.takeException(), isNull);
      final order = orders.orders.single;
      expect(order.state, PurchaseOrderState.draft);
      expect(
        [for (final l in order.lines) (l.serviceId, l.description, l.quantity, l.unit, l.unitPriceCents, l.vatRatePercent)],
        [('beer', 'Beer', 6, 'box', 1000, 20), ('coffee', 'Coffee', 2, 'box', 2000, 5.5), ('lemon', 'Lemonade', 12, 'box', 300, 5.5)],
      );
    });
  }

  testWidgets('a desk shows four lines without scrolling', (tester) async {
    await _open(tester, const Size(1440, 900), remembered: []);
    await _typeOrder(tester, {..._three, 'Wine': '1'});
    final scroll = tester.state<ScrollableState>(find.ancestor(of: _key('purchase-order-supplier'), matching: find.byType(Scrollable)).first);
    expect(scroll.position.maxScrollExtent, 0);
    expect(tester.getRect(_key('purchase-order-line-3')).bottom, lessThan(tester.getRect(_key('purchase-order-save')).top));
    // one row: the fields of a line stand at one height
    expect(tester.getTopLeft(_key('purchase-order-vat-3')).dy, tester.getTopLeft(_key('purchase-order-item-3')).dy);
  });

  testWidgets('the cursor starts in the supplier, and both lists end with a new one', (tester) async {
    await _open(tester, const Size(1440, 900), remembered: []);
    final focus = FocusManager.instance.primaryFocus!.context!;
    expect(find.ancestor(of: find.byWidget(focus.widget), matching: _key('purchase-order-supplier')), findsWidgets);
    await _tap(tester, 'purchase-order-supplier');
    expect(_key('purchase-order-supplier-new'), findsWidgets);
    await tester.tapAt(const Offset(5, 5));
    await _settle(tester);
    await _tap(tester, 'purchase-order-item-0');
    expect(_key('purchase-order-item-new-0'), findsWidgets);
  });

  testWidgets('a supplier abroad leaves the VAT to be picked, and the order is not saved without it', (tester) async {
    final orders = await _open(tester, const Size(1440, 900), remembered: [], country: 'BE');
    await _typeOrder(tester, {'Beer': '6'});
    await _tap(tester, 'purchase-order-save');
    expect(orders.orders, isEmpty);
    await _pick(tester, 'purchase-order-vat-0', 'No VAT');
    await _tap(tester, 'purchase-order-save');
    expect(orders.orders.single.lines.single.vatRatePercent, isNull);
  });

  testWidgets('what was last paid stands under the price', (tester) async {
    await _open(
      tester,
      const Size(1440, 900),
      remembered: [],
      billed: SupplierBilled([
        (day: DateTime(2026, 12, 22), currency: 'EUR', lines: const [PurchaseLine(lineNo: 1, description: 'Beer', grossCents: 51600, netCents: 43000, serviceId: 'beer', quantity: 2, unit: 'box')]),
      ]),
    );
    await _typeOrder(tester, {'Beer': '6'});
    final last = tester.widget<Text>(_key('purchase-order-last-paid-0')).data!;
    expect(last, allOf(contains('215.00'), contains('22 Dec')));
  });

  testWidgets('a line added after one was removed starts empty', (tester) async {
    await _open(tester, const Size(1440, 900), remembered: []);
    await _typeOrder(tester, {'Beer': '6', 'Coffee': '2'});
    await _tap(tester, 'purchase-order-remove-1');
    await _tap(tester, 'purchase-order-add-line');
    expect([for (final field in ['desc', 'qty', 'price']) _text(tester, 'purchase-order-$field-1')], ['', '', '']);
    expect(_text(tester, 'purchase-order-qty-0'), '6');
  });

  group('saved and marked as sent with one press', () {
    testWidgets('the order is sent, its new price is remembered, and its page follows without the form of a delivery', (tester) async {
      final remembered = <AgreedArticle>[];
      final orders = await _open(tester, const Size(1440, 900), remembered: remembered);
      await _typeOrder(tester, {'Beer': '6'});
      await _type(tester, 'purchase-order-price-0', '11.00');
      await _tap(tester, 'purchase-order-save-sent');
      final order = orders.orders.single;
      expect((order.state, order.lines.single.unitPriceCents), (PurchaseOrderState.sent, 1100));
      expect(remembered.single.netPriceCents, 1100);
      expect(_key('purchase-order-panel-${order.reference}'), findsOneWidget, reason: 'the page of the order');
      expect(_key('purchase-order-receive-usual'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an order that was not saved keeps its page and its entries; the second press makes one order', (tester) async {
      final orders = await _open(tester, const Size(1440, 900), remembered: []);
      await _typeOrder(tester, {'Beer': '6'});
      orders.failsToSave = true;
      await _tap(tester, 'purchase-order-save-sent');
      expect(orders.orders, isEmpty);
      expect(_text(tester, 'purchase-order-qty-0'), '6');
      orders.failsToSave = false;
      await tester.pump(const Duration(seconds: 6)); // the message over the buttons leaves
      await _settle(tester);
      await _tap(tester, 'purchase-order-save-sent');
      expect(orders.orders.single.state, PurchaseOrderState.sent);
    });

    for (final (refusal, why) in [
      (StateError('refused'), 'Press "Mark as sent" to try again.'),
      (const PostgrestException(message: 'an e-mail of this order may be on its way', code: PgCode.objectNotInPrerequisiteState), 'An earlier e-mail of this order'),
      (const PostgrestException(message: 'stale revision', code: PgCode.serializationFailure), 'This changed in the meantime.'),
    ]) {
      testWidgets('a draft that was not marked as sent stands and says why ("$why"); the next press makes no second order', (tester) async {
        final remembered = <AgreedArticle>[];
        final orders = await _open(tester, const Size(390, 844), remembered: remembered);
        await _typeOrder(tester, {'Beer': '6'});
        await _type(tester, 'purchase-order-price-0', '11.00');
        orders
          ..failsToSend = true
          ..sendRefusal = refusal;
        await _tap(tester, 'purchase-order-save-sent');
        final order = orders.orders.single;
        expect(order.state, PurchaseOrderState.draft);
        expect(find.textContaining('The draft is saved, but it was not marked as sent.'), findsOneWidget);
        expect(find.textContaining(why), findsOneWidget);
        expect(_key('purchase-order-form'), findsNothing, reason: 'the page of the order stands, not the form');
        expect(remembered, isEmpty);
        orders.failsToSend = false;
        await tester.pump(const Duration(seconds: 6)); // the message over the buttons leaves
        await _settle(tester);
        await _tap(tester, 'purchase-order-sent-${order.reference}');
        expect(orders.orders.single.state, PurchaseOrderState.sent);
        expect(remembered.single.netPriceCents, 1100, reason: 'what was agreed waited for the order to be sent');
      });
    }

    testWidgets('on a phone with text twice as large both buttons are whole and can be pressed', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, const Size(390, 844), remembered: []);
      const screen = Rect.fromLTWH(0, 0, 390, 844);
      for (final key in ['purchase-order-save', 'purchase-order-save-sent']) {
        final button = tester.getRect(_key(key));
        expect(screen.contains(button.topLeft) && screen.contains(button.bottomRight - const Offset(1, 1)), isTrue, reason: '$key at $button');
        expect(button.height, greaterThanOrEqualTo(48));
        expect(_key(key).hitTestable(), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  });

  group('goods that are already here', () {
    testWidgets('three items: their quantities and new prices are typed, the delivery is confirmed, the prices are remembered', (tester) async {
      final remembered = <AgreedArticle>[];
      final orders = await _open(tester, const Size(1440, 900), remembered: remembered);
      await _typeOrder(tester, _three);
      for (final (i, price) in ['11.00', '21.00', '3.50'].indexed) {
        await _type(tester, 'purchase-order-price-$i', price);
      }
      await _tap(tester, 'purchase-order-remember-2'); // the last one is not to be remembered
      expect(remembered, isEmpty, reason: 'nothing is written before the order is sent');
      await _tap(tester, 'purchase-order-here');
      expect(orders.orders.single.state, PurchaseOrderState.sent);
      expect([for (final a in remembered) (a.itemId, a.netPriceCents, a.unit)], [('beer', 1100, null), ('coffee', 2100, null)]);
      expect(_key('purchase-order-receive-usual'), findsOneWidget, reason: 'everything arrived, today');
      await _tap(tester, 'purchase-order-receive-confirm');
      expect(tester.takeException(), isNull);
      expect(orders.orders.single.state, PurchaseOrderState.received);
      expect([for (final l in orders.orders.single.lines) l.unitPriceCents], [1100, 2100, 350]);
    });

    testWidgets('closing the delivery form leaves an order that waits for its delivery', (tester) async {
      final orders = await _open(tester, const Size(390, 844), remembered: []);
      await _typeOrder(tester, {'Beer': '6'});
      await _tap(tester, 'purchase-order-here');
      await _tap(tester, 'form-sheet-cancel');
      final order = orders.orders.single;
      expect(order.state, PurchaseOrderState.sent);
      expect(_key('purchase-order-receive-usual'), findsNothing);
      expect(_key('purchase-order-receive-${order.reference}'), findsOneWidget);
    });

    testWidgets('an order that could not be marked as sent is shown as saved, and goes on from there', (tester) async {
      final remembered = <AgreedArticle>[];
      final orders = await _open(tester, const Size(1440, 900), remembered: remembered);
      await _typeOrder(tester, {'Beer': '6'});
      await _type(tester, 'purchase-order-price-0', '11.00');
      orders.failsToSend = true;
      await _tap(tester, 'purchase-order-here');
      final order = orders.orders.single;
      expect(order.state, PurchaseOrderState.draft);
      expect(find.textContaining('it was not marked as sent'), findsOneWidget);
      expect(_key('purchase-order-form'), findsNothing, reason: 'a second click cannot make a second order');
      expect(remembered, isEmpty);
      orders.failsToSend = false;
      await _tap(tester, 'purchase-order-sent-${order.reference}');
      expect(orders.orders.single.state, PurchaseOrderState.sent);
      expect(remembered.single.netPriceCents, 1100, reason: 'what was agreed waited for the order to be sent');
      expect(_key('purchase-order-receive-${order.reference}'), findsOneWidget);
    });

    testWidgets('an order that was not saved keeps its page and its entries; the retry makes one order', (tester) async {
      final orders = await _open(tester, const Size(1440, 900), remembered: []);
      await _typeOrder(tester, {'Beer': '6'});
      orders.failsToSave = true;
      await _tap(tester, 'purchase-order-here');
      expect(orders.orders, isEmpty);
      expect(_text(tester, 'purchase-order-qty-0'), '6');
      orders.failsToSave = false;
      await tester.pump(const Duration(seconds: 6)); // the message over the buttons leaves
      await _settle(tester);
      await _tap(tester, 'purchase-order-here');
      expect(orders.orders.single.state, PurchaseOrderState.sent);
    });

    testWidgets('a price that cannot be remembered is told, and the order is sent all the same', (tester) async {
      final orders = await _open(tester, const Size(1440, 900));
      await _typeOrder(tester, {'Beer': '6'});
      await _type(tester, 'purchase-order-price-0', '11.00');
      await _tap(tester, 'purchase-order-here');
      expect(orders.orders.single.state, PurchaseOrderState.sent);
      expect(find.textContaining('could not be remembered for the supplier: Beer'), findsOneWidget);
    });
  });
}
