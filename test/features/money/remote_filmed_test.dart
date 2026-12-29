// SPDX-License-Identifier: AGPL-3.0-or-later
//
// While the app is filmed nothing a business on another server wrote can be read: not on the supplier's and the customer's
// card, not in the sheets of an invitation, not on a purchase order or a sales order that went between the two servers.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/other_server/connect_business.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_line_sheet.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_link_section.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_purchase_part.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_sale_part.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _now = DateTime.utc(2026, 12, 3, 9);

/// Every word the other business wrote in this test.
const _theirs = ['Werkhof', 'werkhof', 'DE811907980', 'Sold out', 'Linen apron', 'LA-7', 'Large blue'];
const _werkhof = OtherBusiness(server: 'https://werkhof.example', name: 'Werkhof', country: 'DE', taxNumber: 'DE811907980');
final _text = 'deskilo://connect?server=werkhof.example&link=00000000-0000-4000-8000-000000000001#${'0a' * 32}';

/// Every text on the screen, also what stands hidden in a field, unless the field shows dots.
String _readable(WidgetTester tester) => [
  for (final w in tester.widgetList<RichText>(find.byType(RichText))) w.text.toPlainText(),
  for (final w in tester.widgetList<EditableText>(find.byType(EditableText)))
    if (!w.obscureText) w.controller.text,
].join('\n');

/// Shows [page] filmed or not.
Future<void> _pump(WidgetTester tester, Widget page, {required bool filmed, List<RemoteLink> links = const [], List<RemoteOrder> orders = const []}) async {
  await pumpApp(
    tester,
    Scaffold(body: SingleChildScrollView(child: page)),
    size: const Size(390, 844),
    overrides: [
      ...standardTestOverrides(
        remoteLinks: FakeRemoteLinks(now: () => _now, links: links),
        remoteOrders: FakeRemoteOrders(now: () => _now, orders: orders),
      ),
      recordingPrivacyProvider.overrideWithValue(filmed),
      supplierRepositoryProvider.overrideWithValue(FakeSupplierRepository()),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.businessesOnOtherServers}),
    ],
  );
  await tester.pumpAndSettle();
}

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// None of [words] can be read while filmed; without filming at least one can, so that the test looks at the right place.
void _reads(WidgetTester tester, {required bool filmed, List<String> words = _theirs}) {
  final shown = _readable(tester);
  final found = [for (final w in words) if (shown.contains(w)) w];
  expect(found, filmed ? isEmpty : isNotEmpty);
}

/// The connection of [side] in [state].
RemoteLink _link(RemoteSide side, {RemoteLinkState state = RemoteLinkState.active, RemoteRenewal? renewal}) =>
    RemoteLink(id: 'link', side: side, partyId: 'party', state: state, business: _werkhof, seen: 's', renewal: renewal);

void main() {
  for (final filmed in const [false, true]) {
    final how = filmed ? 'filmed: not readable' : 'not filmed: readable';

    for (final side in RemoteSide.values) {
      testWidgets('the card of the ${side.name}\'s connection and what is agreed to, $how', (tester) async {
        final party = (side: side, id: 'party');
        await _pump(tester, RemoteLinkSection(workspaceId: 'ws', party: party), filmed: filmed, links: [_link(side)]);
        _reads(tester, filmed: filmed);
        await tester.pumpWidget(const SizedBox.shrink());
        await _pump(tester, RemoteLinkSection(workspaceId: 'ws', party: party), filmed: filmed, links: [
          _link(side, renewal: const RemoteRenewal(waitsForUs: true, business: _werkhof, serverChanged: true, seen: 'n')),
        ]);
        await _tap(tester, 'remote-link-look');
        expect(find.byKey(const ValueKey('other-business-card')), findsOneWidget);
        _reads(tester, filmed: filmed);
      });
    }

    testWidgets('an invitation made and one received, $how', (tester) async {
      final button = ConnectBusinessButton(workspaceId: 'ws', key: const ValueKey('connect'), linkedHere: false, onHere: () {},
          party: const (side: RemoteSide.buyer, id: 'party'));
      await _pump(tester, button, filmed: filmed);
      await _tap(tester, 'connect');
      await _tap(tester, 'connect-business-invite');
      await _tap(tester, 'remote-invitation-make');
      _reads(tester, filmed: filmed, words: const ['deskilo://']);
      expect(find.byKey(const ValueKey('remote-invitation-code')), filmed ? findsNothing : findsOneWidget);
      expect(find.byKey(const ValueKey('remote-invitation-share')), filmed ? findsNothing : findsOneWidget);
      expect(find.byKey(const ValueKey('remote-invitation-copy')), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());

      await _pump(tester, button, filmed: filmed);
      await _tap(tester, 'connect');
      await _tap(tester, 'connect-business-open');
      await tester.enterText(find.byKey(const ValueKey('remote-invitation-field')), _text);
      await tester.pumpAndSettle();
      _reads(tester, filmed: filmed, words: const ['deskilo://']);
      await _tap(tester, 'remote-invitation-show');
      expect(find.byKey(const ValueKey('other-business-card')), findsOneWidget);
      _reads(tester, filmed: filmed);
    });

    testWidgets('a purchase order that was declined, and one that was confirmed, $how', (tester) async {
      const order = PurchaseOrder(id: 'po', reference: 'PO-1', supplierId: 'party', supplierName: 'x', state: PurchaseOrderState.draft,
          currency: 'EUR', revision: 1, lines: []);
      for (final state in const [RemoteOrderState.declined, RemoteOrderState.confirmed]) {
        await _pump(tester, const RemotePurchasePart(workspaceId: 'ws', order: order), filmed: filmed, links: [_link(RemoteSide.buyer)], orders: [
          RemoteOrder(id: 'r', side: RemoteSide.buyer, state: state, sentAt: _now, documentId: 'po', partyId: 'party', business: 'Werkhof',
              declinedBecause: state == RemoteOrderState.declined ? 'Sold out' : '', lines: const [
                RemoteOrderLine(id: '1', description: 'Linen apron', articleCode: 'LA-7',
                    choice: RemoteLineChoice(asWritten: false, name: 'Large blue', variant: 'Large blue', code: 'LA-7')),
              ]),
        ]);
        expect(find.byKey(const ValueKey('remote-order-state')), findsOneWidget);
        _reads(tester, filmed: filmed);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('a sales order from another server and the sheet of its line, $how', (tester) async {
      await _pump(tester, const RemoteSalePart(workspaceId: 'ws', orderId: 'so'), filmed: filmed, orders: [
        RemoteOrder(id: 'r', side: RemoteSide.seller, state: RemoteOrderState.open, sentAt: _now, documentId: 'so', partyId: 'party',
            business: 'Werkhof', lines: const [
              RemoteOrderLine(id: '1', description: 'Linen apron', articleCode: 'LA-7', doubts: [RemoteLineDoubt.noItem]),
            ]),
      ]);
      expect(find.byKey(const ValueKey('remote-order-from')), findsOneWidget);
      _reads(tester, filmed: filmed);
      await _tap(tester, 'remote-line-choose-1');
      expect(find.byType(RemoteLineSheet), findsOneWidget);
      _reads(tester, filmed: filmed);
    });
  }
}
