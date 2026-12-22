// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where a quote or order line's price comes from, as the app reads and sends it: the server's words, the map beside the
// lines of every revision (a sent or confirmed one too), the one key a save sends, the refusal naming both prices, and
// the list price and discount the order confirmation prints.
import 'dart:convert';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/data/supabase_customer_quote_repository.dart';
import 'package:deskilo/features/money/data/supabase_line_price_reader.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/line_price.dart';
import 'package:deskilo/features/money/domain/order_report.dart';
import 'package:deskilo/features/money/domain/quote_report.dart';
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:deskilo/features/money/presentation/report_defaults_trading.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

final _en = AppLocalizationsEn();
const _format = AppFormat(locale: 'en', currencyCode: 'EUR');

const _line = StandaloneLine(
  description: 'Enamel mug',
  quantity: '12',
  unitCode: 'piece',
  unitLabel: 'pc',
  unitPrice: '45',
  grossPrice: true,
  lineId: 'l-1',
  itemId: 'item-mug',
  supply: 'goods',
);

/// A frozen line as the issuer writes it, with nothing of its price's source.
Map<String, Object?> _frozen(String price) => {
  'label': 'Enamel mug',
  'supply': 'goods',
  'vat_percent': 20,
  'commercial': {
    'version': 1,
    'line_id': 'l-1',
    'quantity': '12',
    'unit': {'code': 'piece', 'label': 'pc'},
    'unit_price': {'amount': price, 'currency': 'EUR', 'basis': 'gross', 'base_quantity': '1'},
    'supply': 'goods',
    'tax_facts': <String, Object?>{},
    'amounts': {'currency': 'EUR', 'net_minor': '45000', 'tax_minor': '9000', 'gross_minor': '54000'},
  },
};

Map<String, Object?> _revision(Map<String, Object?> over) => {
  'revision': 1,
  'draft_version': 1,
  'ordered_on': '2026-11-16',
  'issued_on': '2026-11-16',
  'valid_until': '2026-12-16',
  ...over,
};

CustomerOrder _order(Map<String, Object?> revision) => CustomerOrder.fromJson({
  'order_id': 'o',
  'subject_id': 's',
  'reference': 'ORD-2026-0007',
  'status': 'confirmed',
  'revisions': [_revision(revision)],
});

void main() {
  setUpAll(initializeDateFormatting);

  group('the wire', () {
    test('every source is read by its word, and a word of a newer server is no source', () {
      expect(
        [for (final s in LinePriceSource.values) s.wire],
        ['negotiated_price', 'negotiated_discount', 'order_discount', 'promo', 'list', 'manual', 'none'],
      );
      for (final s in LinePriceSource.values) {
        expect(LinePrice.fromJson({'source': s.wire})?.source, s);
      }
      expect(LinePrice.fromJson({'source': 'price_list_2030'}), isNull);
    });

    test('a quote or order save sends where the price comes from; an invoice line never does', () {
      const price = LinePrice(LinePriceSource.negotiatedPrice, listUnitPrice: '50');
      final line = _line.withPrice(price);
      expect(line.toDatedWire()['price_source'], 'negotiated_price');
      expect(line.toDatedWire().keys, isNot(contains('list_unit_price')), reason: 'the server gives it, nobody sends it');
      expect(line.toWire().keys, isNot(contains('price_source')));
      expect(_line.toDatedWire().keys, isNot(contains('price_source')), reason: 'not known, so the server keeps its own');
    });

    test('no copy of a line loses where its price comes from', () {
      final line = _line.withPrice(LinePrice.manual);
      for (final copy in [
        line.copyWith(quantity: '3'),
        line.withLineId('x'),
        line.withLineNo('0010'),
        line.withRequestedOn(DateTime(2026)),
        line.withVariant('v'),
        line.withService(null),
        line.withGoods((itemId: 'item-mug', tags: const [])),
      ]) {
        expect(copy.price, same(LinePrice.manual));
      }
    });

    test('the configured price is read with its list price; nothing configured is no price', () {
      final found = ConfiguredLinePrice.fromJson(const {
        'found': true,
        'unit_price': '45',
        'basis': 'gross',
        'list_unit_price': '50',
        'discount_percent': '10',
        'agreed_from': '2026-03-01',
        'source': 'negotiated_discount',
      });
      expect(found.price.agreedFrom, DateTime(2026, 3));
      expect((found.unitPrice, found.gross, found.price.source), ('45', true, LinePriceSource.negotiatedDiscount));
      expect((found.price.listUnitPrice, found.price.discountPercent), ('50', '10'));
      final none = ConfiguredLinePrice.fromJson(const {'found': false, 'unit_price': null, 'source': 'none'});
      expect((none.unitPrice, none.price.source), (null, LinePriceSource.none));
    });
  });

  group('the server', () {
    /// The client whose server answers [body] with [status]; what was asked goes to [seen].
    SupabaseClient client(String body, {int status = 200, void Function(http.Request)? seen}) => SupabaseClient(
      'http://localhost',
      'anon',
      httpClient: MockClient((request) async {
        seen?.call(request);
        return http.Response(body, status, headers: {'content-type': 'application/json'}, request: request);
      }),
    );

    test('is asked for the price of the line on the document', () async {
      late Map<String, Object?> params;
      final reader = SupabaseLinePriceReader(
        client(
          '{"found":true,"unit_price":"270","basis":"gross","list_unit_price":"300","source":"negotiated_price"}',
          seen: (request) {
            expect(request.url.path, endsWith('/rpc/order_line_price_v1'));
            params = (jsonDecode(request.body) as Map).cast<String, Object?>();
          },
        ),
      );
      final price = await reader.linePrice(
        'w',
        LinePriceQuestion(itemId: 'item-mug', unit: 'box', memberId: 'c-1', quantity: 'two', onDate: DateTime(2026, 12, 4)),
      );
      expect((price.unitPrice, price.price.source), ('270', LinePriceSource.negotiatedPrice));
      expect(params, {
        'p_workspace_id': 'w',
        'p_member_id': 'c-1',
        'p_item_id': 'item-mug',
        'p_variant_id': null,
        'p_unit': 'box',
        'p_quantity': null,
        'p_on_date': '2026-12-04',
        'p_currency': null,
      });
    });

    test('refuses moved prices by a kind of their own, for an order and a quote', () async {
      final refused = client(
        '{"code":"DKQ13","message":"refused","details":"line_1_unit_price:50:42,line_2_unit_price:7:","hint":null}',
        status: 400,
      );
      const facts = ['line_1_unit_price:50:42', 'line_2_unit_price:7:'];
      await expectLater(
        SupabaseCustomerOrderRepository(refused).confirm('w', 'o', revision: 1, version: 1),
        throwsA(
          isA<OrderRefusal>()
              .having((r) => r.kind, 'kind', OrderRefusalKind.pricesChanged)
              .having((r) => r.missing, 'missing', facts),
        ),
      );
      await expectLater(
        SupabaseCustomerQuoteRepository(refused).send('w', 'q', revision: 1, version: 1),
        throwsA(
          isA<QuoteRefusal>()
              .having((r) => r.kind, 'kind', QuoteRefusalKind.pricesChanged)
              .having((r) => r.missing, 'missing', facts),
        ),
      );
    });

    test('goods to deliver without an address refuse the confirmation by a kind of its own', () async {
      final refused = client(
        '{"code":"DKQ15","message":"refused","details":"delivery_address","hint":null}',
        status: 400,
      );
      await expectLater(
        SupabaseCustomerOrderRepository(refused).confirm('w', 'o', revision: 1, version: 1),
        throwsA(isA<OrderRefusal>().having((r) => r.kind, 'kind', OrderRefusalKind.addressMissing)),
      );
    });
  });

  group('a revision', () {
    const prices = {
      'l-1': {'source': 'negotiated_discount', 'list_unit_price': '50', 'discount_percent': '10'},
    };

    test('a confirmed order and a sent quote keep it beside their frozen lines', () {
      final order = _order({'status': 'confirmed', 'lines': [_frozen('45')], 'line_prices': prices});
      expect(order.current!.lines.single.price?.source, LinePriceSource.negotiatedDiscount);
      expect(order.current!.lines.single.price?.listUnitPrice, '50');
      final quote = QuoteRevision.fromJson(
        JsonReader.of(_revision({'status': 'sent', 'lines': [_frozen('45')], 'line_prices': prices}), context: 'test'),
      );
      expect(quote.lines.single.price?.discountPercent, '10');
    });

    test('a draft reads it by the line\'s identity; a server that says nothing leaves it unknown', () {
      Map<String, Object?> draft([Map<String, Object?>? given]) => {
        'status': 'draft',
        'lines': [_line.toWire()],
        'line_prices': ?given,
      };
      expect(_order(draft(prices)).draft!.lines.single.price?.source, LinePriceSource.negotiatedDiscount);
      expect(_order(draft()).draft!.lines.single.price, isNull);
    });

    test('the confirmation prints the list price and the discount only where the price was reduced', () {
      Map<String, Object?> printed(String price, Map<String, Object?> source) {
        final order = _order({
          'status': 'confirmed',
          'lines': [_frozen(price)],
          'line_prices': {'l-1': source},
        });
        final data = orderReportData(
          order,
          order.current!,
          customer: (name: 'Atelier Lumi', address: ''),
          format: quoteFormatsFor(language: 'en', formatLocale: 'en', currency: 'EUR'),
          head: (kind: '', issuedBy: ''),
        );
        return (data['lines']! as List).single as Map<String, Object?>;
      }

      final less = printed('45', prices['l-1']!);
      expect((less['list_price'], less['discount']), ('€50.00', '10%'));
      final deal = printed('45', const {'source': 'negotiated_price', 'list_unit_price': '50'});
      expect((deal['list_price'], deal['discount']), ('€50.00', ''));
      final list = printed('50', const {'source': 'list', 'list_unit_price': '50'});
      expect((list['list_price'], list['discount']), ('', ''));
      final dearer = printed('60', const {'source': 'negotiated_price', 'list_unit_price': '50'});
      expect(dearer['list_price'], '', reason: 'a price above the list price is not announced to the customer');
      final typed = printed('45', const {'source': 'manual'});
      expect(typed['list_price'], '');
    });
  });

  group('the order confirmation', () {
    /// The body of the confirmation of one line, printed by the app's own bands.
    String body(Map<String, Object?> line) => renderReportBands(
      bands: tradingDocumentBands('order', _en),
      data: {
        'lines': [
          {'no': '0010', 'label': 'Mugs', 'qty': '12', 'unit_price': '45.00', 'amount': '540.00', 'wanted': '', ...line},
        ],
      },
    )!.body.whereType<ReportTableRow>().first.cells.first;

    test('says the list price and the percentage beside a reduced price, and nothing beside another', () {
      expect(body({'list_price': '50.00', 'discount': '10%'}), contains('45.00 (${_en.linePriceList} 50.00, −10%)'));
      expect(body({'list_price': '50.00', 'discount': ''}), contains('45.00 (${_en.linePriceList} 50.00)'));
      expect(body({'list_price': '', 'discount': ''}), isNot(contains(_en.linePriceList)));
    });

    test('says it in the letter layout too, and no other document does', () {
      String letter(String kind) => defaultLetterLayoutXml(kind, const LetterStrings());
      expect(letter('order'), contains('{{ line.list_price }}'));
      for (final other in ['quote', 'invoice', 'purchase_order']) {
        expect(letter(other), isNot(contains('list_price')));
      }
    });
  });

  group('the refusal of moved prices', () {
    test('names each line with both prices, or that nothing is configured any more', () {
      final moved = LinePriceChange.parse('line_2_unit_price:50:42.5')!;
      expect((moved.line, moved.saved, moved.now), (2, '50', '42.5'));
      expect(moved.fact, 'line_2_unit_price:50:42.5');
      expect(LinePriceChange.parse('line_1_unit_price:50:')!.now, isNull);
      expect(LinePriceChange.parse('line_1_quantity'), isNull);
    });

    test('is said with the amounts of the business for an order and a quote', () {
      const facts = ['line_2_unit_price:50:42.5', 'line_3_unit_price:7:'];
      final order = orderRefusalText(
        _en,
        const OrderRefusal(OrderRefusalKind.pricesChanged, missing: facts),
        format: _format,
      );
      expect(order, contains(_en.linePriceMoved('2', _format.money(5000), _format.money(4250))));
      expect(order, contains(_en.linePriceGone('3', _format.money(700))));
      expect(
        quoteRefusalText(_en, const QuoteRefusal(QuoteRefusalKind.pricesChanged, missing: facts), format: _format),
        order,
      );
    });
  });
}
