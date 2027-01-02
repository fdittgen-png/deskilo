// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lists of the orders and the quotes over the wire: what is asked, what an answer is read as, and which answer alone leads to
// the way of an older server. Every other fault stays one.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/server_error.dart' show serverErrorCode;
import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/data/supabase_customer_quote_repository.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonShapeException;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _orders = 'customer_orders_page_v1';
const _quotes = 'customer_quotes_page_v1';

/// The functions asked of a server, with what each was asked.
class _Wire {
  final List<(String, Map<String, Object?>)> asked = [];

  /// What a function answers: a fault is a map with a code.
  final Map<String, Object?> answers = {};

  late final client = SupabaseClient('http://localhost', 'key', httpClient: MockClient((request) async {
    final name = request.url.pathSegments.last;
    asked.add((name, jsonDecode(request.body) as Map<String, Object?>));
    final answer = answers[name];
    if (answer is Exception) throw answer;
    final fault = answer is Map && answer['code'] != null;
    return http.Response(jsonEncode(answer), fault ? 400 : 200, request: request, headers: {'content-type': 'application/json'});
  }));

  Iterable<String> get names => asked.map((a) => a.$1);
}

Map<String, Object?> _fault(String code, [String? details]) => {'code': code, 'message': 'no', 'details': details};

/// A page of the orders, with what [more] changes.
Map<String, Object?> _answer([Map<String, Object?> more = const {}]) => {
  'orders': [
    {
      'order_id': 'o-1', 'subject_id': 'c-1', 'customer_name': 'Atelier Lumi', 'reference': 'ORD-1', 'status': 'invoiced', //
      'order_type': 'sales', 'amendment': 2, 'requested_on': '2026-12-05', 'ship_confirmed_on': null, 'currency': 'EUR',
      'totals': {'total_cents': 12000, 'currency': 'EUR'}, 'incomplete': false, 'late': true, 'goods_to_deliver': true,
      'delivery': {'state': 'partial', 'delivered': '2', 'ordered': '6', 'left': '4', 'counts_lines': false},
      'invoicing': {'invoice_id': 'i-1', 'number': 'INV-1'}, 'payment': {'state': 'open'},
    },
    {'order_id': 'o-2', 'subject_id': 'c-2', 'customer_name': 'Bo', 'reference': null, 'status': 'draft', 'order_type': 'sales', 'totals': null},
  ],
  'counts': {'draft': 1, 'confirmed': 7, 'invoiced': 1, 'cancelled': 0, 'to-deliver': 1, 'part-delivered': 1, 'late': 1},
  'matched': 9,
  'totals': [
    {'currency': 'EUR', 'total_cents': 12000},
    {'currency': 'USD', 'total_cents': 500},
  ],
  'without_total': 1,
  'next': {'sort': 'total', 'value': 12000, 'id': 'o-2', 'created': '2026-12-01T10:00:00.123456Z'},
  ...more,
};

/// Two whole orders of an older server.
const _whole = [
  {'order_id': 'o-2', 'subject_id': 'c-2', 'reference': 'ORD-2', 'status': 'draft', 'revisions': <Object?>[]},
  {'order_id': 'o-1', 'subject_id': 'c-1', 'reference': 'ORD-1', 'status': 'confirmed', 'revisions': <Object?>[]},
];

void main() {
  test('the whole question goes out, and the place of the next page comes back to the server as it was', () async {
    final wire = _Wire()..answers[_orders] = _answer();
    final repository = SupabaseCustomerOrderRepository(wire.client);
    const query = SalesListQuery(
      status: 'invoiced', type: 'sales', standing: 'late', projectId: 'p-1', customerIds: ['c-1'], text: ' élan ', sort: 'total', //
      descending: true,
    );
    final page = await repository.ordersPage('w-1', query, limit: 2);
    await repository.ordersPage('w-1', query, limit: 2, after: page.next);
    expect(wire.names, [_orders, _orders]);
    expect(wire.asked.first.$2, {
      'p_workspace_id': 'w-1',
      'p_query': {
        'status': 'invoiced', 'type': 'sales', 'standing': 'late', 'project_id': 'p-1', 'customer_ids': ['c-1'], 'text': 'élan', //
        'sort': 'total', 'descending': true,
      },
      'p_limit': 2,
    });
    expect(wire.asked.last.$2['p_after'], _answer()['next']);
  });

  test('what is not asked is left out, and no customer is not every customer', () async {
    final wire = _Wire()..answers[_orders] = _answer();
    final repository = SupabaseCustomerOrderRepository(wire.client);
    await repository.ordersPage('w-1', const SalesListQuery(text: ' '));
    await repository.ordersPage('w-1', const SalesListQuery(customerIds: []));
    expect(wire.asked.first.$2['p_query'], isEmpty);
    expect(wire.asked.last.$2['p_query'], {'customer_ids': <Object?>[]});
  });

  test('a page is read: its rows, and the numbers over all the question finds', () async {
    final wire = _Wire()..answers[_orders] = _answer();
    final page = await SupabaseCustomerOrderRepository(wire.client).ordersPage('w-1', const SalesListQuery());
    final row = page.rows.first;
    expect((row.id, row.customerName, row.status, row.amendment), ('o-1', 'Atelier Lumi', OrderStatus.invoiced, 2));
    expect((row.totals?.totalCents, row.late, row.delivery?.count?.delivered, row.invoice?.number), (12000, true, '2', 'INV-1'));
    expect(page.rows.last.totals, isNull, reason: 'an amount nobody knows is not zero');
    expect((page.matched, page.withoutTotal, page.counts['confirmed']), (9, 1, 7));
    expect(page.totals, {'EUR': 12000, 'USD': 500}, reason: 'each currency for itself');
  });

  for (final (name, answer) in [
    ('no answer', null),
    ('a list', const <Object?>[]),
    ('no rows', _answer({'orders': null})),
    ('no counts', _answer({'counts': null})),
    ('no number', _answer({'matched': null})),
    ('a word for a sum', _answer({'totals': [{'currency': 'EUR', 'total_cents': 'much'}]})),
    ('a state it does not know', _answer({'orders': [{'order_id': 'o', 'subject_id': 'c', 'status': 'sold'}]})),
  ]) {
    test('an answer of another shape is a fault, never an empty list: $name', () async {
      final wire = _Wire()..answers[_orders] = answer;
      await expectLater(
        SupabaseCustomerOrderRepository(wire.client).ordersPage('w-1', const SalesListQuery()),
        throwsA(anyOf(isA<JsonShapeException>(), isA<FormatException>())),
      );
      expect(wire.names, [_orders]);
    });
  }

  group('a server that does not know the function', () {
    test('is asked for the whole orders, and not for the page again', () async {
      final wire = _Wire()
        ..answers[_orders] = _fault(PgCode.pgrstFunctionNotFound)
        ..answers['customer_orders_v1'] = _whole;
      final repository = SupabaseCustomerOrderRepository(wire.client);
      const known = (names: {'c-1': 'Atelier Lumi'}, currency: 'EUR');
      final page = await repository.ordersPage('w-1', const SalesListQuery(), limit: 1, known: known);
      expect((page.rows.single.id, page.matched, page.counts['confirmed']), ('o-2', 2, 1));
      final next = await repository.ordersPage('w-1', const SalesListQuery(), limit: 1, after: page.next, known: known);
      expect((next.rows.single.id, next.rows.single.customerName, next.next), ('o-1', 'Atelier Lumi', null));
      expect(wire.names, [_orders, 'customer_orders_v1'], reason: 'the next page is made of the same answer');
      await repository.ordersPage('w-1', const SalesListQuery(text: 'lumi'), known: known);
      expect(wire.names.where((n) => n == _orders), hasLength(1), reason: 'it was told once');
    });

    test('is asked for the whole quotes', () async {
      final wire = _Wire()
        ..answers[_quotes] = _fault(PgCode.pgrstFunctionNotFound)
        ..answers['customer_quotes_v1'] = const [
          {'quote_id': 'q-1', 'subject_id': 'c-1', 'reference': 'QUO-1', 'status': 'draft', 'expired': false, 'revisions': <Object?>[]},
        ];
      final page = await SupabaseCustomerQuoteRepository(wire.client).quotesPage('w-1', const SalesListQuery());
      expect(page.rows.single.id, 'q-1');
      expect(page.counts, {'draft': 1, 'sent': 0, 'accepted': 0});
    });
  });

  group('no other fault leads to the whole lists, and it stays what it is:', () {
    for (final (name, code) in const [
      ('no right', DkCode.dkn01),
      ('a word refused', DkCode.dkq06),
      ('a time limit', PgCode.queryCanceled),
      ('a function missing inside the function', PgCode.undefinedFunction),
    ]) {
      test(name, () async {
        final wire = _Wire()
          ..answers[_orders] = _fault(code)
          ..answers[_quotes] = _fault(code)
          ..answers['customer_orders_v1'] = _whole
          ..answers['customer_quotes_v1'] = const <Object?>[];
        final orders = SupabaseCustomerOrderRepository(wire.client);
        final quotes = SupabaseCustomerQuoteRepository(wire.client);
        for (var i = 0; i < 2; i++) {
          await expectLater(orders.ordersPage('w-1', const SalesListQuery()), throwsA(_is(code)));
          await expectLater(quotes.quotesPage('w-1', const SalesListQuery()), throwsA(_is(code)));
        }
        expect(wire.names, [_orders, _quotes, _orders, _quotes], reason: 'asked anew each time, and nothing else');
      });
    }

    test('a lost connection', () async {
      final wire = _Wire()..answers[_orders] = http.ClientException('Connection reset by peer');
      await expectLater(
        SupabaseCustomerOrderRepository(wire.client).ordersPage('w-1', const SalesListQuery()),
        throwsA(isNot(isA<OrderRefusal>())),
      );
      expect(wire.names, isNot(contains('customer_orders_v1')));
    });
  });
}

/// The fault with [code]: a refusal the app has words for, or the fault as the server gave it.
Matcher _is(String code) => code == DkCode.dkn01 || code == DkCode.dkq06
    ? anyOf(isA<OrderRefusal>(), isA<QuoteRefusal>())
    : predicate((Object e) => serverErrorCode(e) == code, 'the fault $code');
