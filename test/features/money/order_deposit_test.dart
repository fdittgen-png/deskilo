// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit from the order's own page, over the Demo's own money, on a phone and at the desk with larger text: an
// order made from a quote asks for it, from More and from the hint of the payment form, shows it and invoices the
// rest; an order without a quote and a person without the right are not offered it.
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _home = demoFirstSpaceId;
final _en = AppLocalizationsEn();

/// Lets the futures and frames of one interaction finish: a few bounded pumps. The Demo was read in real time, and so are
/// its answers.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Taps [key], brought into view first.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await _settle(tester);
  await tester.tap(target);
  await _settle(tester);
}

/// The words inside the part of the page that has [key].
Finder _in(String key, String words) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.textContaining(words));

/// The Demo's reference business with a confirmed order made from an accepted quote whose deposit was given back, so
/// that a new one can be asked.
class _Business {
  _Business._(this.fixture, this.container, this.orderId);

  final DemoFixture fixture;
  final ProviderContainer container;
  final String orderId;

  /// Reads the business before a page is pumped, for a person with [permissions] and with the functions [without]
  /// switched off; the Demo's own where they are not given.
  static Future<_Business> open(
    WidgetTester tester, {
    Set<WorkspacePermission>? permissions,
    WorkspaceFeature? without,
  }) async {
    late final _Business business;
    await tester.runAsync(() async {
      final fixture = DemoFixture.build();
      final container = ProviderContainer(
        overrides: [
          ...demoOverrides(fixture),
          dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
          if (permissions != null) myPermissionsProvider.overrideWithValue(permissions),
          if (without != null)
            enabledFeaturesSyncProvider.overrideWithValue({
              for (final f in WorkspaceFeature.values)
                if (f != without) f,
            }),
        ],
      )..listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      final quote = (await container.read(customerQuoteRepositoryProvider).quotes(_home)).singleWhere((q) => q.deposit != null);
      final money = fixture.space(DemoSpaceKey.home).money;
      final deposit = money.invoices.firstWhere((i) => i.id == quote.deposit!.invoiceId);
      await money.standaloneInvoiceCommands.issueCreditNote(
        workspaceId: _home,
        invoiceId: deposit.id,
        requestId: 'given-back',
        lines: [for (final l in deposit.lines) (lineId: l.commercialLineId!, quantity: '1')],
      );
      final orders = container.read(customerOrderRepositoryProvider);
      final made = await orders.fromQuote(_home, quote.id);
      final commands = container.read(customerOrderCommandProvider);
      if ((await commands.read(_home, made.orderId))?.draft case final draft?) {
        await commands.confirm(_home, made.orderId, revision: draft.revision, version: draft.draftVersion);
      }
      business = _Business._(fixture, container, made.orderId);
    });
    addTearDown(business.container.dispose);
    return business;
  }

  /// Shows the order [id], the one made from the quote unless another is named, at [width] with text a third larger.
  Future<void> show(WidgetTester tester, double width, {String? id}) async {
    final router = GoRouter(routes: [GoRoute(path: '/', builder: (_, _) => CustomerOrderScreen(orderId: id ?? orderId))]);
    addTearDown(router.dispose);
    await pumpApp(
      tester,
      null,
      router: router,
      size: Size(width, 900),
      textScale: 1.3,
      frame: (app) => UncontrolledProviderScope(container: container, child: app),
    );
    await _settle(tester);
  }

  /// The deposit that stands on the order is paid whole.
  Future<void> pay(WidgetTester tester) => tester.runAsync(() async {
    final money = fixture.space(DemoSpaceKey.home).money;
    final deposit = (await container.read(customerOrderCommandProvider).read(_home, orderId))!.deposit!;
    await money.invoiceCommands.matchInvoice(
      invoiceId: deposit.invoiceId,
      paymentLedgerId: money.seedPayment('demo-customer-lumi', deposit.amountCents),
      resolution: MatchResolution.exact,
    );
    container.invalidate(customerOrderProvider((workspaceId: _home, orderId: orderId)));
  });
}

/// Closes the sheet that shows [key].
Future<void> _close(WidgetTester tester, String key) async {
  Navigator.of(tester.element(find.byKey(ValueKey(key)))).pop();
  await _settle(tester);
}

/// The orders of the business, by id.
Future<Set<String>> _idsOf(WidgetTester tester, FakeCustomerOrderRepository orders) async =>
    (await tester.runAsync(() async => {for (final o in (await orders.orders(_home)).orders) o.id}))!;

/// Looks behind More, where there is one, and at the payment form: neither offers a deposit.
Future<void> _expectNotOffered(WidgetTester tester) async {
  if (find.byKey(const ValueKey('order-record-payment')).evaluate().isNotEmpty) {
    await _tap(tester, 'order-record-payment');
    expect(find.text(_en.orderAdvanceHint), findsOneWidget, reason: 'the hint stays as it is');
    expect(find.byKey(const ValueKey('register-payment-instead')), findsNothing);
    await _close(tester, 'register-payment-hint');
  }
  if (find.byKey(const ValueKey('order-more')).evaluate().isNotEmpty) await _tap(tester, 'order-more');
  expect(find.byKey(const ValueKey('order-ask-deposit')), findsNothing);
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('the hint of the payment form leads to a deposit; the order shows it and invoices the rest ($width)', (
      tester,
    ) async {
      final business = await _Business.open(tester);
      await business.show(tester, width);
      await _tap(tester, 'order-record-payment');
      expect(find.text(_en.orderAdvanceHint), findsOneWidget);
      await _tap(tester, 'register-payment-instead');
      expect(find.byKey(const ValueKey('register-payment-submit')), findsNothing, reason: 'the payment form is left');
      await _tap(tester, 'quote-deposit-check');
      expect(_in('quote-deposit-document', '1,121.04'), findsWidgets);
      await _tap(tester, 'quote-deposit-issue');
      await _close(tester, 'quote-deposit-done');
      expect(_in('order-deposit', '1,121.04'), findsWidgets);
      expect(_in('order-deposit', 'Not paid yet'), findsOneWidget);
      expect(find.text('Invoice the rest'), findsOneWidget);

      await business.pay(tester);
      await _settle(tester);
      expect(_in('order-deposit', 'Paid on'), findsOneWidget);
      await _tap(tester, 'order-invoice');
      await _tap(tester, 'order-invoice-check');
      expect(_in('order-invoice-document', 'Less deposit invoice no.'), findsOneWidget);
      expect(_in('order-invoice-document', '2,615.76'), findsWidgets);
      await _tap(tester, 'order-invoice-issue');
      await _close(tester, 'order-invoice-done');
      final money = business.fixture.space(DemoSpaceKey.home).money;
      expect(money.invoices.where((i) => i.totalCents == 261576 && i.lines.any((l) => l.deductsDeposit)), hasLength(1));
      expect(find.text('Invoice the rest'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('More asks the deposit too; while one stands the hint is as it was ($width)', (tester) async {
      final business = await _Business.open(tester);
      await business.show(tester, width);
      await _tap(tester, 'order-more');
      await _tap(tester, 'order-ask-deposit');
      final help = tester.widget<HelpDot>(find.descendant(of: find.byKey(const ValueKey('quote-deposit-front')), matching: find.byType(HelpDot)));
      expect(help.anchor, 'user.money.quotes.deposit');
      await _tap(tester, 'quote-deposit-check');
      await _tap(tester, 'quote-deposit-issue');
      await _close(tester, 'quote-deposit-done');
      expect(_in('order-deposit', 'Not paid yet'), findsOneWidget);
      await _expectNotOffered(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an order without a quote offers no deposit ($width)', (tester) async {
      final business = await _Business.open(tester);
      final orders = business.container.read(customerOrderRepositoryProvider) as FakeCustomerOrderRepository;
      final before = await _idsOf(tester, orders);
      orders.seedConfirmed(
        _home,
        subjectId: 'demo-customer-lumi',
        lines: const [
          StandaloneLine(
            description: 'Mugs',
            quantity: '2',
            unitCode: 'piece',
            unitLabel: 'pc',
            unEceCode: 'C62',
            unitPrice: '10',
          ),
        ],
        orderedOn: DateTime(2026, 12, 17),
      );
      final own = (await _idsOf(tester, orders)).difference(before).single;
      await business.show(tester, width, id: own);
      expect(find.byKey(const ValueKey('order-record-payment')), findsOneWidget);
      await _expectNotOffered(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a person who may not issue invoices is not offered a deposit ($width)', (tester) async {
      final business = await _Business.open(tester, permissions: const {WorkspacePermission.viewFinances});
      await business.show(tester, width);
      expect(find.byKey(const ValueKey('order-summary')), findsOneWidget);
      expect(find.byKey(const ValueKey('order-record-payment')), findsNothing);
      await _expectNotOffered(tester);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('standalone invoices switched off while the sheet is open: the sentence says so, nothing is issued', (tester) async {
    final business = await _Business.open(tester);
    await business.show(tester, 390);
    await _tap(tester, 'order-record-payment');
    await _tap(tester, 'register-payment-instead');
    final spaces = business.fixture.space(DemoSpaceKey.home).workspaces.workspaces;
    final at = spaces.indexWhere((w) => w.id == _home);
    spaces[at] = spaces[at].copyWith(
      featureFlags: {...spaces[at].featureFlags, WorkspaceFeature.standaloneInvoicing.dbKey: false},
    );
    await _tap(tester, 'quote-deposit-check');
    final said = tester.widget<Text>(find.byKey(const ValueKey('quote-deposit-said'))).data;
    expect(said, _en.quoteFeatureOff, reason: 'quotes are off with them, and the server says that');
    expect(find.byKey(const ValueKey('quote-deposit-issue')), findsNothing);
  });

  for (final off in [WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.customerQuotes]) {
    testWidgets('while ${off.name} is off neither the hint nor More offers a deposit', (tester) async {
      final business = await _Business.open(tester, without: off);
      await business.show(tester, 1440);
      expect(find.byKey(const ValueKey('order-record-payment')), findsOneWidget);
      await _expectNotOffered(tester);
    });
  }
}
