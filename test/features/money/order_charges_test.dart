// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery charges of a quote or an order while it is composed: what the lines and the headers keep and send, and the
// block "Charges" under the lines.
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/charge_code.dart';
import 'package:deskilo/features/money/domain/customer_order_header.dart';
import 'package:deskilo/features/money/domain/customer_quote_header.dart';
import 'package:deskilo/features/money/domain/sales_policy.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/presentation/standalone/document_charges.dart';
import 'package:deskilo/features/money/providers/charge_code_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:deskilo/features/money/providers/sales_policy_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'support/document_page.dart' show documentRates;
import 'unfinished_draft_bench.dart';

const _group = '11111111-1111-4111-8111-111111111111';

/// A charge line as the server answers it.
StandaloneLine _line(String id, String price, {bool auto = true, String group = _group, String? no}) =>
    StandaloneLine.fromJson(JsonReader.of({
      'line_id': id,
      'description': 'Freight',
      'quantity': '1',
      'unit': {'code': 'flat', 'label': 'flat', 'un_ece_code': 'LS'},
      'unit_price': price,
      'supply': 'general',
      'line_no': no,
      'charge': {'code': 'FREIGHT', 'auto': auto, 'group': group},
    }, context: 'test'));

void main() {
  test('a charge line keeps its key through a load, every copy and a save', () {
    final line = _line('c1', '10').withLineNo('0030').withPrice(null).copyWith(unitPrice: '12');
    expect(line.charge, const DocumentCharge(code: 'FREIGHT', auto: true, group: _group));
    expect(line.toDatedWire()['charge'], {'code': 'FREIGHT', 'auto': true, 'group': _group});
    expect(line.toWire()['charge'], {'code': 'FREIGHT', 'auto': true, 'group': _group});
  });

  test('the headers read the declined codes and name them only once they were said', () {
    expect(const QuoteHeader().toWire(), isNot(contains('charges_declined')));
    final quote = QuoteHeader.fromJson(const {'charges_declined': ['FREIGHT']});
    expect(quote.toWire()['charges_declined'], ['FREIGHT']);
    final order = const CustomerOrderHeader().withChargesDeclined(const ['FREIGHT']);
    expect(order.chargesDeclined, ['FREIGHT']);
    expect(order.toWire()['charges_declined'], ['FREIGHT']);
  });

  group('the charges of a draft', () {
    test('one split over two rates is one row and is sent as its two lines', () {
      final charges = DocumentCharges()..on = true;
      expect(charges.take([_line('c1', '6'), _line('c2', '4')]), isEmpty);
      expect(charges.rows, hasLength(1));
      expect(charges.rows.single.totalMinorIn('EUR'), 1000);
      expect(charges.toLines('en', const {}).map((l) => l.unitPrice), ['6', '4']);
    });

    test('a typed amount goes whole to the first part and the server shares it', () {
      final charges = DocumentCharges()
        ..on = true
        ..take([_line('c1', '6', auto: false), _line('c2', '4', auto: false)]);
      charges.rows.single.amount.text = '20';
      final sent = charges.toLines('en', const {});
      expect(sent.map((l) => l.unitPrice), ['20', '0']);
      expect(sent.map((l) => l.lineId), ['c1', 'c2']);
    });

    test('a removed automatic charge is declined, and asking for it again takes it back', () {
      final charges = DocumentCharges()
        ..on = true
        ..take([_line('c1', '10')]);
      charges.remove(charges.rows.single);
      expect(charges.rows, isEmpty);
      expect(charges.declined, ['FREIGHT']);
      charges.askAgain('FREIGHT');
      expect(charges.declined, isEmpty);
      expect(charges.asked, {'FREIGHT'});
    });

    test('a charge gives its number up when a line took it', () {
      final charges = DocumentCharges()
        ..on = true
        ..take([_line('c1', '10', no: '0030')]);
      expect(charges.toLines('en', const {30}).single.lineNo, isNull);
      expect(charges.toLines('en', const {10}).single.lineNo, '0030');
    });

    test('while the feature is off no charge is sent', () {
      final charges = DocumentCharges()
        ..on = false
        ..take([_line('c1', '10')]);
      expect(charges.toLines('en', const {}), isEmpty);
    });

    test('while the feature is off a typed charge is sent, and a refusal finds it by its place', () {
      final charges = DocumentCharges()
        ..on = false
        ..take([_line('c1', '10'), _line('c2', '5', auto: false, group: 'typed')]);
      expect(charges.toLines('en', const {}).map((l) => l.lineId), ['c2']);
      expect(charges.rowAt(0)?.parts.single.lineId, 'c2');
    });
  });

  testWidgets('a quote has the block too, keeps a typed charge and says who stops it', (tester) async {
    final bench = await openUnfinishedDraft(
      tester,
      Routes.moneyQuoteEdit('quote-1'),
      width: 1280,
      extra: [
        enabledFeatureKeysProvider.overrideWithValue({'standaloneInvoicing', 'billingCustomers', 'customerQuotes', 'salesOrders', 'deliveryCharges'}),
        chargeCodeRepositoryProvider.overrideWithValue(InMemoryChargeCodes.starter()),
      ],
    );
    await tester.ensureVisible(find.byKey(const ValueKey('quote-add-charge')));
    await tapDraft(tester, 'quote-add-charge');
    await tapDraft(tester, 'quote-add-charge-PACKING');
    await tapDraft(tester, 'quote-save-draft');
    Future<List<String?>> charges() async => [
      for (final l in (await bench.quotes.quote(bench.workspaceId, 'quote-1')).draft!.lines) l.charge?.code,
    ];
    expect(await charges(), [null, null, 'PACKING']);
    bench.customers.policies.charges[(SalesPolicyScope.customer, 'c-1')] = false;
    await tester.enterText(find.byKey(const ValueKey('quote-charge-0-amount')), '9');
    await tapDraft(tester, 'quote-save-draft');
    expect(find.text('No delivery charges here: stopped by the customer.'), findsOneWidget);
    expect(find.text('“Packing” was not saved: delivery charges are stopped (customer).'), findsOneWidget);
  });

  group('the block under the lines of an order', () {
    const mug = StandaloneLine(
      description: 'Mug',
      quantity: '2',
      unitCode: 'piece',
      unitLabel: 'pc',
      unEceCode: 'C62',
      unitPrice: '8',
      lineNo: '10',
    );

    /// Opens the order with [charges] after its one line, with the feature [on].
    Future<UnfinishedDraftBench> open(
      WidgetTester tester, {
      List<StandaloneLine> charges = const [],
      bool on = true,
      PartialDelivery held = PartialDelivery.standard,
      CustomerOrderHeader? header,
    }) => openUnfinishedDraft(
      tester,
      Routes.moneyOrderEdit('order-1'),
      width: 1280,
      lines: [mug, ...charges],
      orderHeader: header,
      extra: [
        enabledFeatureKeysProvider.overrideWithValue({'standaloneInvoicing', 'salesOrders', if (on) 'deliveryCharges'}),
        chargeCodeRepositoryProvider.overrideWithValue(InMemoryChargeCodes.starter()),
        deliveryChargesPolicyProvider.overrideWith((ref, key) async => held),
      ],
    );

    /// Scrolls to the control [key] and taps it.
    Future<void> tapAt(WidgetTester tester, String key) async {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tapDraft(tester, key);
    }

    testWidgets('a charge that came by itself has no field, stands in no line, and counts in the total', (tester) async {
      await open(tester, charges: [_line('c1', '10', no: '20')]);
      expect(find.byKey(const ValueKey('order-charge-0-automatic')), findsOneWidget);
      expect(find.byKey(const ValueKey('order-charge-0-amount')), findsNothing);
      expect(find.byKey(const ValueKey('order-line-editor-1')), findsNothing);
      expect(find.textContaining('26.00'), findsWidgets);
    });

    testWidgets('one split over two rates is one row with its parts', (tester) async {
      await open(tester, charges: [_line('c1', '6', no: '20'), _line('c2', '4', no: '30')]);
      expect(find.byKey(const ValueKey('order-charge-0-parts')), findsOneWidget);
      expect(find.byKey(const ValueKey('order-charge-1-remove')), findsNothing);
    });

    testWidgets('a typed charge starts at the amount of its code and is saved with its key', (tester) async {
      final bench = await open(tester);
      await tapAt(tester, 'order-add-charge');
      await tapDraft(tester, 'order-add-charge-PACKING');
      expect(draftField(tester, 'order-charge-0-amount').controller.text, startsWith('5'));
      await tester.enterText(find.byKey(const ValueKey('order-charge-0-amount')), '7');
      await tapDraft(tester, 'order-save-draft');
      final stored = (await bench.orders.orderById(bench.workspaceId, 'order-1')).draft!.lines.last;
      expect((stored.unitPrice, stored.charge?.code, stored.charge?.auto), ('7', 'PACKING', false));
    });

    testWidgets('a new charge says before it is saved which VAT it bears', (tester) async {
      await openUnfinishedDraft(
        tester,
        Routes.moneyOrderEdit('order-1'),
        width: 1280,
        lines: [mug],
        extra: [
          enabledFeatureKeysProvider.overrideWithValue({'standaloneInvoicing', 'salesOrders', 'deliveryCharges'}),
          chargeCodeRepositoryProvider.overrideWithValue(InMemoryChargeCodes(const [
            ChargeCode(code: 'HANDLING', label: 'Handling', vatRateId: 'r-55', amountMinor: 300),
            ChargeCode(code: 'PACKING', label: 'Packing', amountMinor: 500),
          ])),
          vatRatesProvider.overrideWith((ref) async => documentRates),
        ],
      );
      await tapAt(tester, 'order-add-charge');
      await tapDraft(tester, 'order-add-charge-HANDLING');
      expect(find.text('VAT 5.5%'), findsOneWidget);
      await tapAt(tester, 'order-add-charge');
      await tapDraft(tester, 'order-add-charge-PACKING');
      expect(find.text('VAT as on the goods'), findsOneWidget);
    });

    testWidgets('removed it is declined; asked for again it comes with the next save', (tester) async {
      final bench = await open(tester, charges: [_line('c1', '10', no: '20')]);
      Future<List<String>?> declined() async =>
          (await bench.orders.orderById(bench.workspaceId, 'order-1')).draftHeader.chargesDeclined;
      await tapAt(tester, 'order-charge-0-remove');
      await tapDraft(tester, 'order-save-draft');
      expect(await declined(), ['FREIGHT']);
      await tapAt(tester, 'order-add-charge');
      await tapDraft(tester, 'order-add-charge-FREIGHT');
      expect(find.byKey(const ValueKey('order-charge-asked-FREIGHT')), findsOneWidget);
      await tapDraft(tester, 'order-save-draft');
      expect(await declined(), isEmpty);
    });

    testWidgets('on the page of the confirmed order the charge is one of its lines', (tester) async {
      final bench = await open(tester, charges: [_line('c1', '10', no: '20')]);
      final draft = (await bench.orders.orderById(bench.workspaceId, 'order-1')).draft!;
      await bench.orders.confirm(bench.workspaceId, 'order-1', revision: draft.revision, version: draft.draftVersion);
      final page = tester.element(find.byType(Scaffold).first);
      ProviderScope.containerOf(page).invalidate(customerOrderProvider);
      GoRouter.of(page).go(Routes.moneyOrder('order-1'));
      await settleDraft(tester);
      expect(find.descendant(of: find.byKey(const ValueKey('order-line-1')), matching: find.textContaining('Freight')), findsOneWidget);
      expect(find.textContaining('10.00'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('stopped by the customer it says so and offers nothing', (tester) async {
      await open(tester, held: const PartialDelivery(allowed: false, source: SalesPolicySource.customer));
      expect(find.text('No delivery charges here: stopped by the customer.'), findsOneWidget);
      expect(find.byKey(const ValueKey('order-add-charge')), findsNothing);
    });

    testWidgets('the word of the order holds over its customer', (tester) async {
      await open(tester, header: const CustomerOrderHeader({'policies': {'delivery_charges': false}}));
      expect(find.text('No delivery charges here: stopped by the order.'), findsOneWidget);
    });

    testWidgets('with the feature off nothing is shown and no charge is sent', (tester) async {
      final bench = await open(tester, on: false, charges: [_line('c1', '10', no: '20')]);
      expect(find.byKey(const ValueKey('order-charges')), findsNothing);
      await tapDraft(tester, 'order-save-draft');
      final stored = (await bench.orders.orderById(bench.workspaceId, 'order-1')).draft!.lines;
      expect(stored.map((l) => l.charge), [null]);
    });

    testWidgets('with the feature off a typed charge is said, refused at the block, and saved without once removed', (tester) async {
      final bench = await open(tester, on: false, charges: [_line('c1', '10', no: '20', auto: false)]);
      const words = 'Delivery charges are switched off here. Remove the charge to save the document.';
      final said = find.byKey(const ValueKey('order-charges-stopped'));
      expect(tester.widget<Text>(said).data, words);
      expect(find.byKey(const ValueKey('order-add-charge')), findsNothing);
      await tapDraft(tester, 'order-save-draft');
      expect(find.text(words), findsNWidgets(2), reason: 'the block and the refusal say the same words');
      expect(tester.widget<Text>(said).style?.color, isNotNull);
      await tapAt(tester, 'order-charge-0-remove');
      expect(find.byKey(const ValueKey('order-charges')), findsNothing);
      await tapDraft(tester, 'order-save-draft');
      final stored = (await bench.orders.orderById(bench.workspaceId, 'order-1')).draft!.lines;
      expect(stored.map((l) => l.charge), [null]);
    });

    testWidgets('a refused charge names the level that stops it, at the block', (tester) async {
      final bench = await open(tester, charges: [_line('c1', '10', no: '20', auto: false)]);
      // stopped since the page read what holds for the customer
      bench.customers.policies.charges[(SalesPolicyScope.customer, 'c-1')] = false;
      await tapDraft(tester, 'order-save-draft');
      expect(find.text('No delivery charges here: stopped by the customer.'), findsOneWidget);
      expect(find.text('“Freight” was not saved: delivery charges are stopped (customer).'), findsOneWidget);
      expect(find.byKey(const ValueKey('order-charge-0-remove')), findsOneWidget);
    });
  });
}
