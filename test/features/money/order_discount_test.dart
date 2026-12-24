// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The discount on an order, as the app reads, asks, sends, shows and prints it: what is a discount, the header key that
// carries it, the question for a line's price that names it, the field with its refusals, the price the customer's
// agreement would have given, and what an amendment does to a price the customer accepted.
import 'dart:convert';

import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/features/money/data/supabase_line_price_reader.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/domain/order_report.dart';
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/report_defaults_trading.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_editor_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_order_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/line_price_provider.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/mock_providers.dart';
import '../../helpers/open_line.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _format = AppFormat(locale: 'en', currencyCode: 'EUR');
final _day = DateTime(2026, 11, 21);

/// The configured prices of the mugs: list 10.00, 8.50 agreed with the customer; at 5 % and 20 % on the order 9.50 and
/// 8.00. Only the discounts a test uses are known.
class _Prices implements LinePriceReader {
  final asked = <LinePriceQuestion>[];

  static const _discounted = {'5': '9.5', '20': '8'};

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    asked.add(question);
    return switch (_discounted[question.orderDiscount]) {
      final price? => ConfiguredLinePrice(
        unitPrice: price,
        price: LinePrice(
          LinePriceSource.orderDiscount,
          listUnitPrice: '10',
          discountPercent: question.orderDiscount,
          negotiatedUnitPrice: '8.5',
        ),
      ),
      null => const ConfiguredLinePrice(
        unitPrice: '8.5',
        price: LinePrice(LinePriceSource.negotiatedPrice, listUnitPrice: '10'),
      ),
    };
  }
}

const _mugs = StandaloneLine(
  description: 'Mugs',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unEceCode: 'C62',
  unitPrice: '',
  itemId: 'item-mugs',
  supply: 'goods',
  price: LinePrice.none,
);

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  capacity: 'business',
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// Lets the futures and frames of one interaction finish: a few bounded pumps.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

typedef _Setup = ({FakeCustomerOrderRepository orders, _Prices prices, String workspaceId});

/// Opens [screen] on order-1, a draft of twelve mugs and a line typed by hand, with the discount [discount]; [confirmed]
/// has it confirmed and amended first.
Future<_Setup> _open(WidgetTester tester, Widget screen, {String discount = '', bool confirmed = false, int most = 100}) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final prices = _Prices();
  final orders = FakeCustomerOrderRepository(clock: () => _day)
    ..linePrices = prices
    ..discountMost = () => most;
  final customers = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => screen),
        GoRoute(path: '/money/:rest(.*)', builder: (_, _) => const Scaffold(body: Text('left'))),
      ],
    ),
    overrides: [
      ...standardTestOverrides(),
      customerOrderRepositoryProvider.overrideWithValue(orders),
      linePriceReaderProvider.overrideWithValue(prices),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      // these pages are reached with the customers' feature on
      billingCustomersReadableProvider.overrideWithValue(true),
      myPermissionsProvider.overrideWithValue(const {
        WorkspacePermission.issueInvoices,
        WorkspacePermission.viewFinances,
      }),
    ],
  );
  await _settle(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(workspaceId, _lumi);
  await orders.saveDraft(
    workspaceId,
    input: OrderDraftInput(
      subjectId: 'c-1',
      lines: [_mugs, _mugs.copyWith(unitPrice: '7').withPrice(LinePrice.manual)],
      orderedOn: _day,
      header: const CustomerOrderHeader().withDiscount(discount),
    ),
  );
  if (confirmed) {
    await orders.confirm(workspaceId, 'order-1', revision: 1, version: 1);
    await orders.amend(workspaceId, 'order-1');
  }
  container
    ..invalidate(billingCustomersProvider(workspaceId))
    ..invalidate(customerOrderProvider((workspaceId: workspaceId, orderId: 'order-1')));
  await _settle(tester);
  prices.asked.clear();
  return (orders: orders, prices: prices, workspaceId: workspaceId);
}

Finder _within(String key, Type type) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(type));

/// The price in the field of line [index], as a number.
num _price(WidgetTester tester, int index) =>
    num.parse(tester.widget<TextField>(_within('standalone-line-$index-price', TextField)).controller!.text);

/// The words of the fact [key] of a line.
String _fact(WidgetTester tester, String key) => tester.widget<Text>(_within(key, Text)).data!;

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(_within('order-discount', TextField), text);
  await _settle(tester);
}

Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.tap(target);
  await _settle(tester);
}

AppFormat _formatOf(WidgetTester tester) => appFormatOf(tester.element(find.byType(Scaffold).first));

String _lessText(WidgetTester tester, num percent) => _en.linePriceLessPercent(
  _en.linePriceOrderDiscount,
  _formatOf(tester).money(1000),
  _formatOf(tester).ratePercent(percent),
);

void main() {
  setUpAll(initializeDateFormatting);

  group('a discount', () {
    test('is 0 to 100 with at most two decimals, kept without trailing zeros', () {
      expect([for (final t in ['0', '5', '05', '12.5', '12.50', '99.99', '100', '100.00']) orderDiscountOf(t)],
          ['0', '5', '5', '12.5', '12.5', '99.99', '100', '100']);
      for (final t in ['', '-1', '100.01', '5.123', '1e1', 'five', '5,5']) {
        expect(orderDiscountOf(t), isNull, reason: t);
      }
    });

    test('is judged by its shape and the most the business allows, except the one confirmed', () {
      expect(orderDiscountProblem('', most: 0), isNull);
      expect(orderDiscountProblem('5.123', most: 100), OrderDiscountProblem.shape);
      expect(orderDiscountProblem('10', most: 10), isNull);
      expect(orderDiscountProblem('10.01', most: 10), OrderDiscountProblem.aboveMost);
      expect(orderDiscountProblem('12.50', most: 10, confirmed: '12.5'), isNull);
      expect(orderDiscountMost(null), 100, reason: "the registry's default sets no limit");
    });

    test('is a header key: read as text or number, sent as typed when it is none, and cleared as null', () {
      expect(CustomerOrderHeader.fromJson(const {'discount_percent': '12.5'}).discountPercent, '12.5');
      expect(CustomerOrderHeader.fromJson(const {'discount_percent': 5}).discountPercent, '5');
      expect(const CustomerOrderHeader().discountPercent, isNull);
      const header = CustomerOrderHeader({'payment_method': 'cash'});
      expect(header.withDiscount('12.50').toWire(), {'payment_method': 'cash', 'discount_percent': '12.5'});
      expect(header.withDiscount('five').toWire()['discount_percent'], 'five');
      expect(header.withDiscount('5').withDiscount('').toWire(), {'payment_method': 'cash', 'discount_percent': null});
    });

    test('is named in the question for a price only when there is one, and answers what was agreed', () async {
      final sent = <Map<String, Object?>>[];
      final client = SupabaseClient('https://example.test', 'key', httpClient: MockClient((request) async {
        sent.add((jsonDecode(request.body) as Map).cast<String, Object?>());
        return http.Response(
          '{"found": true, "unit_price": "9.5", "basis": "gross", "list_unit_price": "10", "discount_percent": "5", '
          '"agreed_from": null, "source": "order_discount", "negotiated_unit_price": "8.5"}',
          200,
          request: request,
          headers: {'content-type': 'application/json'},
        );
      }));
      addTearDown(client.dispose);
      final reader = SupabaseLinePriceReader(client);
      final answer = await reader.linePrice('ws', const LinePriceQuestion(itemId: 'i', unit: 'piece', orderDiscount: '12.5'));
      await reader.linePrice('ws', const LinePriceQuestion(itemId: 'i', unit: 'piece'));
      expect(sent.first['p_discount_percent'], 12.5);
      expect(sent.last.keys, isNot(contains('p_discount_percent')));
      expect((answer.unitPrice, answer.price.source, answer.price.negotiatedUnitPrice),
          ('9.5', LinePriceSource.orderDiscount, '8.5'));
    });

    test('is refused in words: above the maximum with it, any other shape as a fact of the order', () {
      expect(
        orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.discountTooHigh, missing: ['discount_percent:10']), format: _format),
        _en.orderDiscountTooHigh(_format.ratePercent(10)),
      );
      expect(
        orderRefusalText(_en, const OrderRefusal(OrderRefusalKind.incomplete, missing: ['discount_percent'])),
        _en.orderIncomplete(_en.orderDiscountFact),
      );
    });
  });

  group('the order confirmation', () {
    Map<String, Object?> printed(Map<String, Object?> header) {
      final order = CustomerOrder.fromJson({
        'order_id': 'o',
        'subject_id': 's',
        'status': 'confirmed',
        'revisions': [
          {
            'revision': 1,
            'draft_version': 1,
            'ordered_on': '2026-11-16',
            'status': 'confirmed',
            'header': header,
            'lines': const [
              {
                'label': 'Mugs',
                'supply': 'goods',
                'vat_percent': 20,
                'commercial': {
                  'version': 1,
                  'line_id': 'l-1',
                  'quantity': '12',
                  'unit': {'code': 'piece', 'label': 'pc'},
                  'unit_price': {'amount': '9.5', 'currency': 'EUR', 'basis': 'gross', 'base_quantity': '1'},
                  'supply': 'goods',
                  'tax_facts': <String, Object?>{},
                  'amounts': {'currency': 'EUR', 'net_minor': '9500', 'tax_minor': '1900', 'gross_minor': '11400'},
                },
              },
            ],
            'line_prices': const {
              'l-1': {'source': 'order_discount', 'list_unit_price': '10', 'discount_percent': '5', 'negotiated_unit_price': '8.5'},
            },
          },
        ],
      });
      return orderReportData(
        order,
        order.current!,
        customer: (name: 'Atelier Lumi', address: ''),
        format: quoteFormatsFor(language: 'en', formatLocale: 'en', currency: 'EUR'),
        head: (kind: '', issuedBy: ''),
      );
    }

    test('says the discount, and per line the list price and the percentage, but never what was agreed', () {
      final data = printed(const {'discount_percent': '5'});
      expect(data['order_discount'], '5%');
      final line = (data['lines']! as List).single as Map<String, Object?>;
      expect((line['unit_price'], line['list_price'], line['discount']), ('€9.50', '€10.00', '5%'));
      expect('$data', isNot(contains('8.5')));
      expect(printed(const {})['order_discount'], '');
      expect(printed(const {'discount_percent': '0'})['order_discount'], '');
    });

    test('prints it under the dates, in the bands and in the letter, and in no other document', () {
      String header(String discount) => '${renderReportBands(
        bands: tradingDocumentBands('order', _en),
        data: {'number': 'ORD-1', 'ordered': '16 Nov', 'lines': const <Object?>[], 'order_discount': discount},
      )!.header.map((n) => n is ReportMuted ? n.text : '')}';
      expect(header('5%'), contains(_en.orderDiscountLine('5%')));
      expect(header(''), isNot(contains(_en.orderDiscountLine(''))));
      expect(defaultLetterLayoutXml('order', const LetterStrings()), contains('{{ order_discount }}'));
      expect(defaultLetterLayoutXml('quote', const LetterStrings()), isNot(contains('order_discount')));
    });
  });

  group('the editor', () {
    const editor = CustomerOrderEditorScreen(orderId: 'order-1');
    const source = 'order-line-0-price-source';
    final wouldBe = find.byKey(const ValueKey('order-line-0-price-source-negotiated'));

    testWidgets('gives the lines the discount, says what was agreed, and keeps a typed price', (tester) async {
      final setup = await _open(tester, editor);
      await openLine(tester, 0);
      await openLine(tester, 1);
      expect((_price(tester, 0), _price(tester, 1)), (8.5, 7));
      expect(wouldBe, findsNothing);

      await _type(tester, '5');
      expect((_price(tester, 0), _price(tester, 1)), (9.5, 7));
      expect(_fact(tester, source), _lessText(tester, 5));
      expect(_fact(tester, 'order-line-0-price-source-negotiated'), _en.linePriceNegotiatedWouldBe(_formatOf(tester).money(850)));
      expect(_fact(tester, 'order-line-1-price-source'), _en.linePriceManual);
      expect(setup.prices.asked.map((q) => q.orderDiscount), ['5'], reason: 'the typed line asks for nothing');

      await _tap(tester, 'order-save-draft');
      expect(tester.widget<Text>(find.byKey(const ValueKey('order-said'))).data, _en.quoteDraftSaved);
      final draft = (await setup.orders.orderById(setup.workspaceId, 'order-1')).draft!;
      expect(draft.header.discountPercent, '5');
      expect([for (final l in draft.lines) (l.unitPrice, l.price?.source)],
          [('9.5', LinePriceSource.orderDiscount), ('7', LinePriceSource.manual)]);

      await _type(tester, '');
      expect(_price(tester, 0), 8.5);
      expect(_fact(tester, source), isNot(contains(_en.linePriceOrderDiscount)));
      expect(wouldBe, findsNothing);
      await _tap(tester, 'order-save-draft');
      expect((await setup.orders.orderById(setup.workspaceId, 'order-1')).draft!.header.discountPercent, isNull);
    });

    testWidgets('says a wrong discount under the field, and a save is refused with the reason', (tester) async {
      final setup = await _open(tester, editor);
      await _type(tester, '5.123');
      expect(find.text(_en.orderDiscountShape), findsOneWidget);
      await _tap(tester, 'order-save-draft');
      expect(tester.widget<Text>(find.byKey(const ValueKey('order-said'))).data, _en.orderIncomplete(_en.orderDiscountFact));
      expect((await setup.orders.orderById(setup.workspaceId, 'order-1')).draft!.header.discountPercent, isNull);
      await _type(tester, '20');
      expect(find.text(_en.orderDiscountShape), findsNothing);
    });

    testWidgets('says the most the business allows when a save is refused above it', (tester) async {
      await _open(tester, editor, most: 10);
      await _type(tester, '20');
      await _tap(tester, 'order-save-draft');
      expect(tester.widget<Text>(find.byKey(const ValueKey('order-said'))).data,
          _en.orderDiscountTooHigh(_formatOf(tester).ratePercent(10)));
    });

    testWidgets('an amendment keeps the confirmed price until the discount changes, and has it back with the old one', (tester) async {
      final setup = await _open(tester, editor, discount: '5', confirmed: true);
      await openLine(tester, 0);
      expect(tester.widget<TextField>(_within('order-discount', TextField)).controller!.text, '5');
      expect(_price(tester, 0), 9.5);
      expect(find.byKey(const ValueKey('standalone-line-0-price-reset')), findsOneWidget);

      await _type(tester, '20');
      expect(_price(tester, 0), 8);
      expect(find.byKey(const ValueKey('standalone-line-0-price-reset')), findsNothing);
      setup.prices.asked.clear();
      await _type(tester, '5');
      expect(_price(tester, 0), 9.5);
      expect(setup.prices.asked, isEmpty, reason: 'the accepted price needs no question');

      await _type(tester, '20');
      await _tap(tester, 'order-save-draft');
      await _tap(tester, 'order-save-draft');
      final line = (await setup.orders.orderById(setup.workspaceId, 'order-1')).draft!.lines.first;
      expect((line.unitPrice, line.price?.listUnitPrice, line.price?.discountPercent), ('8', '10', '20'),
          reason: 'taken off the list price once, however often it is saved');
    });
  });

  testWidgets("the order's page says the discount", (tester) async {
    await _open(tester, const CustomerOrderScreen(orderId: 'order-1'), discount: '5');
    expect(tester.widget<Text>(find.byKey(const ValueKey('order-discount'))).data,
        _en.orderDiscountLine(_formatOf(tester).ratePercent(5)));
    expect(_fact(tester, 'order-line-0-price-source'), _lessText(tester, 5));
  });
}
