// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a purchase order whose linked supplier shipped 3 of 5: its days, its deliveries, and the form of a receipt
// that starts with the 3; and the same page where the supplier said nothing.
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_record.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(390, 844), _desk = Size(1440, 900);
final _today = DateTime(2026, 12, 27);

/// Two lines of 5, the second shipped on a day of its own; [told] false: the supplier said nothing.
PurchaseOrder _order({String variant = '', bool told = true}) => PurchaseOrder.fromJson({
  'id': 'o1', 'reference': '2026-0004', 'supplier_id': 's1', 'supplier_name': 'Boismont', 'state': 'sent',
  'currency': 'EUR', 'revision': 1, 'expected_on': '2026-12-30', if (told) 'seller_ships_on': '2027-01-04',
  'lines': [
    {'line_no': 1, 'description': 'Mats', 'variant': variant, 'quantity': 5, 'unit_price_cents': 100, if (told) 'seller_ships_on': '2027-01-04'},
    {'line_no': 2, 'description': 'Belts', 'quantity': 5, 'unit_price_cents': 100, if (told) 'seller_ships_on': '2027-01-08'},
  ],
});

/// What the server says once 3 mats left with a carrier, and another delivery went back whole.
const _shipment = {
  'ships_on': '2027-01-04',
  'lines': [
    {'id': 'a', 'line_no': 1, 'shipped': '3', 'on_the_way': '3', 'proposed': '3'},
    {'id': 'b', 'line_no': 2, 'shipped': '0', 'on_the_way': '0', 'proposed': '0'},
  ],
  'deliveries': [
    {
      'number': 1, 'delivered_on': '2026-12-26', 'carrier_name': 'DHL', 'tracking_code': 'JD0140', 'left_out': 2,
      'lines': [{'id': 'a', 'line_no': 1, 'quantity': '3'}],
    },
    {'number': 2, 'delivered_on': '2026-12-27', 'taken_back': true, 'lines': [{'id': 'a', 'line_no': 1, 'quantity': '1', 'taken_back': '1'}]},
  ],
};

/// Answers with the shared order and counts how often it is asked; [fails]: from the second time on it cannot.
class _Server implements CounterpartRepository {
  _Server({this.shipment, this.fails = false});

  Map<String, Object?>? shipment;
  final bool fails;
  int reads = 0;

  @override
  Future<List<Counterpart>?> of(String workspaceId) async {
    reads++;
    if (fails && reads > 1) throw Exception('Connection closed before full header was received');
    return [
      Counterpart.fromJson({
        'id': 'c1', 'side': 'buyer', 'partner_name': 'Boismont', 'origin': 'purchase_order', 'received': false,
        'state': 'linked', 'version': 1, 'revision': 1, 'proposed_at': '2026-12-22T09:00:00Z',
        'payload': const {'reference': 'PO-4', 'currency': 'EUR', 'net_cents': 1000, 'lines': <Object?>[]},
        'documents': const {'purchase_order': 'o1'},
        'shipment': ?shipment,
      }),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Opens the page of the order on a screen of [size], its text [text] times as large; the orders it reads and writes.
Future<FakePurchaseOrderRepository> _open(
  WidgetTester tester,
  _Server server, {
  bool told = true,
  bool linkedOrders = true,
  String variant = '',
  Size size = _phone,
  double text = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final order = _order(told: told, variant: variant);
  final orders = FakePurchaseOrderRepository(suppliers: () => const [], services: () => const [], now: () => _today)
    ..orders.add(order);
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: PurchaseOrderDetails(
          order: order,
          workspaceId: 'ws',
          canWrite: true,
          letterhead: (name: 'Atelier', data: const {}),
        ),
      ),
    ),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.purchases,
          WorkspaceFeature.purchaseOrders,
          if (linkedOrders) WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      purchaseOrderRepositoryProvider.overrideWithValue(orders),
      businessDayProvider.overrideWithValue(_today),
      counterpartRepositoryProvider.overrideWithValue(server),
      partyLinksProvider.overrideWith((ref, key) async => const []),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.managePurchases}),
    ],
  );
  await tester.pumpAndSettle();
  return orders;
}

/// Opens the form of a receipt.
Future<void> _receive(WidgetTester tester) async {
  final button = find.byKey(const ValueKey('purchase-order-receive-2026-0004'));
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// What the field of line [no] holds.
String _typed(WidgetTester tester, int no) => tester
    .widget<EditableText>(
      find.descendant(of: find.byKey(ValueKey('purchase-order-receive-line-$no')), matching: find.byType(EditableText)),
    )
    .controller
    .text;

void main() {
  for (final (size, text) in [(_phone, 1.0), (_phone, 2.0), (_desk, 1.0)]) {
    testWidgets('the page says when the supplier ships and what is on its way, ${size.width} wide, text x$text', (tester) async {
      final orders = await _open(tester, _Server(shipment: _shipment), size: size, text: text);
      expect(tester.takeException(), isNull);
      expect(find.textContaining('Wanted by'), findsOneWidget);
      expect(find.textContaining('Boismont says it ships on'), findsOneWidget);
      expect(find.byKey(const ValueKey('purchase-order-seller-ships-1')), findsNothing, reason: 'the day of the order');
      expect(find.byKey(const ValueKey('purchase-order-seller-ships-2')), findsOneWidget);
      expect(find.textContaining(RegExp(r'^on its way$', caseSensitive: false)), findsOneWidget);
      expect(find.textContaining('not what arrived'), findsOneWidget);
      expect(find.textContaining('DHL'), findsOneWidget);
      expect(find.textContaining('JD0140'), findsOneWidget);
      expect(find.text('2 lines of it are not on this order'), findsOneWidget);
      expect(find.text('All of it was sent back'), findsOneWidget);
      expect(orders.orders.single.lines.every((l) => l.receivedQuantity.isZero), isTrue);
    });
  }

  testWidgets('the help of what is on its way opens the section on a supplier that ships', (tester) async {
    await _open(tester, _Server(shipment: _shipment));
    final card = find.byKey(const ValueKey('purchase-order-on-its-way'));
    final help = tester.widget<HelpDot>(find.descendant(of: card, matching: find.byType(HelpDot)));
    expect(help.anchor, 'user.money.orders.shipment');
  });

  testWidgets('what the supplier ships and has shipped names the variant that is ordered', (tester) async {
    await _open(tester, _Server(shipment: _shipment), variant: 'Colour: Red', size: _desk);
    final sent = find.byKey(const ValueKey('purchase-order-sent-delivery-1'));
    expect(find.descendant(of: sent, matching: find.textContaining('Mats · Colour: Red')), findsOneWidget);
  });

  testWidgets('a variant the order leaves open is read from what the supplier sends', (tester) async {
    final lines = [for (final l in _shipment['lines']! as List) {...l as Map<String, Object?>, if (l['line_no'] == 1) 'variant': 'Farbe: Rot'}];
    await _open(tester, _Server(shipment: {..._shipment, 'lines': lines}), size: _desk);
    final sent = find.byKey(const ValueKey('purchase-order-sent-delivery-1'));
    expect(find.descendant(of: sent, matching: find.textContaining('Mats · Farbe: Rot')), findsOneWidget);
  });

  testWidgets('the tracking code is copied', (tester) async {
    final copied = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied.add((call.arguments as Map)['text']);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester, _Server(shipment: _shipment));
    await tester.ensureVisible(find.byIcon(Icons.copy_outlined));
    await tester.tap(find.byIcon(Icons.copy_outlined));
    await tester.pumpAndSettle();
    expect(copied, ['JD0140']);
  });

  testWidgets('a receipt starts with what was shipped and records what is typed; opening it records nothing', (tester) async {
    final server = _Server(shipment: _shipment);
    final orders = await _open(tester, server);
    await _receive(tester);
    expect((_typed(tester, 1), _typed(tester, 2)), ('3', '0'));
    expect(find.byKey(const ValueKey('purchase-order-receive-shipped')), findsOneWidget);
    expect(orders.orders.single.lines.first.receivedQuantity.isZero, isTrue);

    await tester.enterText(find.byKey(const ValueKey('purchase-order-receive-line-1')), '2');
    final reads = server.reads;
    await tester.tap(find.byKey(const ValueKey('purchase-order-receive-confirm')));
    await tester.pumpAndSettle();
    expect([for (final l in orders.orders.single.lines) l.receivedQuantity.text], ['2', '0']);
    expect(server.reads, greaterThan(reads), reason: 'what is on its way is read again');
  });

  testWidgets('a delivery told since the page was opened is in the form', (tester) async {
    final server = _Server();
    await _open(tester, server);
    expect(find.byKey(const ValueKey('purchase-order-on-its-way')), findsNothing);
    server.shipment = _shipment;
    await _receive(tester);
    expect(_typed(tester, 1), '3');
  });

  for (final (name, server, linkedOrders) in [
    ('the supplier said nothing', _Server.new, true),
    ('the shared orders cannot be read again', () => _Server(shipment: _shipment, fails: true), true),
    ('the business shares no orders', () => _Server(shipment: _shipment), false),
  ]) {
    testWidgets('the form opens with all that is left where $name', (tester) async {
      await _open(tester, server(), told: false, linkedOrders: linkedOrders);
      expect(find.textContaining('says it ships on'), findsNothing);
      expect(find.byKey(const ValueKey('purchase-order-wanted')), findsNothing);
      await _receive(tester);
      expect(find.byKey(const ValueKey('purchase-order-receive-shipped')), findsNothing);
      expect(find.byKey(const ValueKey('purchase-order-receive-usual')), findsOneWidget);
    });
  }
}
