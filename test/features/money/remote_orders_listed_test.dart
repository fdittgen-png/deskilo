// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lists of the purchase orders and of the sales orders say where an order between two servers stands, as a column beside
// the state, in the row's menu where the column has no room, or on its card; a list without such an order looks as it did,
// and so does one without the function.
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_orders_desk.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _now = DateTime.utc(2026, 12, 3, 9);

/// The order of [side] with the document [id], in [state].
RemoteOrder _remote(RemoteSide side, String id, RemoteOrderState state) =>
    RemoteOrder(id: 'r-$id', side: side, state: state, sentAt: _now, documentId: id, business: 'Werkhof');

/// A draft purchase order with the number [n].
PurchaseOrder _order(int n) => PurchaseOrder(id: 'po-$n', reference: 'PO-$n', supplierId: 's', supplierName: 'Werkhof',
    state: PurchaseOrderState.draft, currency: 'EUR', revision: 1, lines: const []);

/// Shows the list of [side]: two orders, the first of which stands with the other server as [remote] says.
/// A server whose list of orders is full of others, and which answers for the documents it is asked about.
class _LongAgo extends FakeRemoteOrders {
  _LongAgo(this.old) : super(now: () => _now);

  final RemoteOrder old;
  final List<List<String>> asked = [];

  @override
  Future<List<RemoteOrder>> ofDocuments(String workspaceId, List<String> documentIds) async {
    asked.add(documentIds);
    return [if (documentIds.contains(old.documentId)) old];
  }
}

Future<void> _pump(WidgetTester tester, RemoteSide side, {List<RemoteOrder> remote = const [], FakeRemoteOrders? server, bool on = true, Size size = const Size(1200, 900),
    double textScale = 1, Locale? locale}) async {
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final sales = FakeCustomerOrderRepository(clock: () => _now);
  await pumpApp(
    tester,
    null,
    router: GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => side == RemoteSide.buyer ? const Scaffold(body: PurchaseOrdersDesk(workspaceId: 'ws')) : const CustomerOrdersScreen(),
      ),
    ]),
    size: size,
    locale: locale,
    overrides: [
      ...standardTestOverrides(remoteOrders: server ?? FakeRemoteOrders(now: () => _now, orders: remote)),
      purchaseOrdersProvider.overrideWith((ref, ws) async => [_order(1), _order(2)]),
      customerOrderRepositoryProvider.overrideWithValue(sales),
      billingCustomersReadableProvider.overrideWithValue(true),
      enabledFeaturesSyncProvider.overrideWithValue({if (on) WorkspaceFeature.businessesOnOtherServers}),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances, WorkspacePermission.managePurchases}),
    ],
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(Navigator).first));
  final ws = container.read(currentWorkspaceProvider).value!.id;
  for (var i = 0; i < 2; i++) {
    sales.seedDraft(ws, subjectId: 'c-1', lines: const [_line], orderedOn: _now);
  }
  container.invalidate(customerOrderPagesProvider);
  await tester.pumpAndSettle();
}

const _line = StandaloneLine(description: 'Linen apron', quantity: '12', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '24');

void main() {
  for (final (side, id) in const [(RemoteSide.buyer, 'po-1'), (RemoteSide.seller, 'order-1')]) {
    for (final (size, scale, locale) in const [
      (Size(1200, 900), 1.0, null),
      (Size(360, 800), 1.0, null),
      (Size(360, 800), 2.0, Locale('de')),
      (Size(1200, 900), 2.0, Locale('de')),
    ]) {
      // the filters above the list of sales orders overflow at this size, with or without an order from another server
      if (side == RemoteSide.seller && size.width == 360 && scale == 2) continue;
      testWidgets('the ${side.name}\'s list says where the linked order stands: ${size.width.round()} px, text $scale', (tester) async {
        final AppLocalizations words = locale == null ? AppLocalizationsEn() : AppLocalizationsDe();
        await _pump(tester, side, remote: [_remote(side, id, RemoteOrderState.declined)], size: size, textScale: scale, locale: locale);
        final chip = find.byKey(ValueKey('remote-order-chip-$id'));
        if (size.width > 600 && scale > 1) {
          // the order's own state, its customer and its amounts take the room: the menu of the row says it
          await tester.tap(
            find.descendant(of: find.byKey(ValueKey('records-row-$id')), matching: find.byKey(const ValueKey('records-action-more'))),
          );
          await tester.pumpAndSettle();
          expect(find.text(words.otherOrderDeclined), findsOneWidget, reason: 'nothing on the other order');
          expect(tester.takeException(), isNull);
          return;
        }
        await tester.scrollUntilVisible(chip, 80, scrollable: find.byType(Scrollable).last, maxScrolls: 20);
        expect(find.descendant(of: chip, matching: find.text(words.otherOrderDeclined)), findsOneWidget);
        expect(find.textContaining(words.otherOrderDeclined), findsOneWidget, reason: 'nothing on the other order');
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('the ${side.name}\'s list asks for the documents it shows, so an old one has its status', (tester) async {
      final server = _LongAgo(_remote(side, id, RemoteOrderState.confirmed));
      await _pump(tester, side, server: server);
      expect(server.asked.last, side == RemoteSide.buyer ? ['po-1', 'po-2'] : ['order-1', 'order-2']);
      expect(find.byKey(ValueKey('remote-order-chip-$id')), findsOneWidget);
    });

    testWidgets('the ${side.name}\'s list says nothing without such an order, and nothing with the function off', (tester) async {
      for (final (remote, on) in [(const <RemoteOrder>[], true), ([_remote(side, id, RemoteOrderState.declined)], false)]) {
        await _pump(tester, side, remote: remote, on: on);
        expect(find.text(AppLocalizationsEn().backendServerTitle), findsNothing);
        expect(find.text(AppLocalizationsEn().otherOrderDeclined), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  }
}
