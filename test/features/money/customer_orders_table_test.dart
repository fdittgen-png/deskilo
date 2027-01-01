// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sales orders as a table. Invariants: an order says its state in one
// short word, and what is delivered and what is to pay in columns of their
// own; its number, its customer, its state and its total stand at every width
// the table is drawn in, in German and French too; what has no room is said
// by the row's menu; and the card keeps the whole sentence.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/ui/kit/status_chip.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/remote_link.dart' show RemoteSide;
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_orders_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/remote_order_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/figures_whole.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

const _ws = 'ws-1';
final _now = DateTime.utc(2026, 12, 3, 9);
const _customer = 'Papierhaus am Marktplatz GmbH & Co. KG';

const _mugs = StandaloneLine(
  description: 'Mugs',
  quantity: '240',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '10',
  supply: 'goods',
  itemId: 'item-mugs',
);

/// One order of 240 mugs, [delivered] of them delivered, invoiced and with [paidMinor] of it paid; with [sent] it came from
/// another server.
Future<AppLocalizations> _pump(
  WidgetTester tester,
  double width,
  String language, {
  double textScale = 1,
  bool sent = false,
  String delivered = '40',
  int paidMinor = 0,
}) async {
  final customers = FakeBillingCustomerRepository()
    ..seed(_ws, const BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: _customer)));
  final orders = FakeCustomerOrderRepository(clock: () => _now)
    ..seedConfirmed(_ws, subjectId: 'c-1', lines: const [_mugs], orderedOn: _now)
    ..seedInvoicedLast(_ws, 'INV-2026-0008', paidMinor: paidMinor);
  final line = orders.linesInForce(_ws, 'order-1').single.lineId!;
  orders.deliveredOf = (_, _) => {line: ExactQuantity.parse(delivered)};
  await tester.pumpWidget(const SizedBox.shrink());
  await pumpApp(
    tester,
    null,
    router: GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => const CustomerOrdersScreen())]),
    size: Size(width, 1000),
    locale: Locale(language),
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(
        remoteOrders: FakeRemoteOrders(
          now: () => _now,
          orders: [
            if (sent)
              RemoteOrder(
                id: 'r-1',
                side: RemoteSide.seller,
                state: RemoteOrderState.declined,
                sentAt: _now,
                documentId: 'order-1',
                business: 'Werkhof',
              ),
          ],
        ),
      ),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
      enabledFeaturesSyncProvider.overrideWithValue({
        for (final f in WorkspaceFeature.values)
          if (f != WorkspaceFeature.recordingPrivacy) f,
      }),
    ],
  );
  await tester.pumpAndSettle();
  return lookupAppLocalizations(Locale(language));
}

Finder _k(String key) => find.byKey(ValueKey(key));
Finder _inRow(Finder finder) => find.descendant(of: _k('records-row-order-1'), matching: finder);
Finder _head(String label) => find.text(label.toUpperCase());

void main() {
  setUpAll(loadRealFonts);

  for (final language in const ['de', 'fr', 'en']) {
    for (final width in const [620.0, 820.0, 1280.0]) {
      testWidgets('$language at ${width.toInt()} px: number, customer, state and total stand, and the state is one word', (tester) async {
        final l10n = await _pump(tester, width, language);
        for (final label in [l10n.invoiceRegisterNumber, l10n.invoicingColCustomer, l10n.invoicingColStatus, l10n.invoiceRegisterTotal]) {
          expect(_head(label), findsOneWidget, reason: label);
        }
        final state = _inRow(find.widgetWithText(StatusChip, l10n.orderStatusInvoiced));
        expect(state, findsOneWidget);
        expect(figureProblems(tester, state), isEmpty);
        expect(_inRow(find.textContaining('INV-2026-0008')), findsNothing, reason: 'no sentence in the table');
        expect(_inRow(find.text(_customer)), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('what is delivered and what is to pay stand in their columns, or in the menu of the row', (tester) async {
    final l10n = await _pump(tester, 1440, 'de');
    expect(_head(l10n.orderDeliveryColumn), findsOneWidget);
    expect(_head(l10n.invoicePageMorePayment), findsOneWidget);
    expect(_inRow(find.text(l10n.orderDeliveryPartial)), findsOneWidget);
    expect(_inRow(find.textContaining('2,880.00')), findsNWidgets(2), reason: 'the total and what is open of it');

    await _pump(tester, 620, 'de');
    await tester.tap(_inRow(_k('records-action-more')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _k('records-action-fact-delivery'), matching: find.text(l10n.orderDeliveryPartial)), findsOneWidget);
    expect(find.descendant(of: _k('records-action-fact-payment'), matching: find.textContaining('2,880.00')), findsOneWidget);
  });

  testWidgets('an order of which nothing is left to do is done, in one word', (tester) async {
    final l10n = await _pump(tester, 820, 'fr', delivered: '240', paidMinor: 288000);
    expect(_inRow(find.widgetWithText(StatusChip, l10n.orderStandDone)), findsOneWidget);
    expect(_inRow(find.text(l10n.orderStatusInvoiced)), findsNothing);
  });

  testWidgets('the card keeps the sentence, on a phone and where twice the text size leaves no table', (tester) async {
    for (final (width, scale) in const [(390.0, 1.0), (620.0, 2.0)]) {
      await _pump(tester, width, 'de', textScale: scale);
      expect(
        find.descendant(of: _k('order-row-order-1'), matching: find.textContaining(RegExp('40 von 240 geliefert · INV-2026-0008.*zu zahlen'))),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('where the order stands with another server goes before state, customer and payment', (tester) async {
    final l10n = await _pump(tester, 1440, 'de', sent: true);
    expect(_inRow(find.text(l10n.otherOrderDeclined)), findsOneWidget);

    await _pump(tester, 620, 'de', sent: true);
    for (final label in [l10n.invoicingColCustomer, l10n.invoicingColStatus, l10n.invoiceRegisterTotal]) {
      expect(_head(label), findsOneWidget, reason: label);
    }
    expect(_inRow(find.text(l10n.otherOrderDeclined)), findsNothing);
    await tester.tap(_inRow(_k('records-action-more')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: _k('records-action-fact-other-server'), matching: find.text(l10n.otherOrderDeclined)), findsOneWidget);
  });
}
