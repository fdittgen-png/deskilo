// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the orders and of the quotes made of whole documents, for the Demo and for an older server: the cases of the pgTAP file
// of the two server functions, so that both answer the same question the same way.
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_order_row.dart' show orderPageOf;
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/customer_quote_row.dart' show quotePageOf;
import 'package:flutter_test/flutter_test.dart';

/// A whole order as an older server answers it.
CustomerOrder _order(
  String id,
  String customer, {
  String status = 'confirmed',
  String type = 'sales',
  int? cents,
  String currency = 'EUR',
  String? wanted,
  String? delivery,
  String? project,
  bool late = false,
  bool open = false,
  String? reference,
}) => CustomerOrder.fromJson({
  'order_id': id,
  'subject_id': customer,
  'reference': reference ?? 'ORD-${id.substring(1)}',
  'status': status,
  'order_type': type,
  'project_id': project,
  'late': late,
  'goods_to_deliver': open,
  if (delivery != null) 'delivery': {'state': delivery, 'lines': const <Object?>[]},
  'revisions': [
    {
      'revision': 1,
      'status': status == 'draft' ? 'draft' : 'confirmed',
      'draft_version': 1,
      'ordered_on': '2026-12-01',
      'requested_on': wanted,
      'lines': const <Object?>[],
      'totals': cents == null ? null : {'net_cents': cents, 'vat_cents': 0, 'total_cents': cents, 'currency': currency},
    },
  ],
});

/// A whole quote as an older server answers it.
CustomerQuote _quote(String id, String status, {int? cents, bool expired = false, String until = '2027-01-10'}) => CustomerQuote.fromJson({
  'quote_id': id,
  'subject_id': 'c-bo',
  'reference': 'QUO-$id',
  'status': status,
  'expired': expired,
  'revisions': [
    {
      'revision': 1,
      'status': status == 'draft' ? 'draft' : 'sent',
      'draft_version': 1,
      'issued_on': '2026-12-01',
      'valid_until': until,
      'lines': const <Object?>[],
      'totals': cents == null ? null : {'net_cents': cents, 'vat_cents': 0, 'total_cents': cents, 'currency': 'EUR'},
    },
  ],
});

const _names = {'c-lumi': 'Atelier Lumi', 'c-elan': 'Ana Élan', 'c-bo': 'bo & fils'};

/// The orders of the business, newest first.
final _all = [
  _order('o10', 'c-lumi', type: 'return', cents: 1000, wanted: '2026-12-13'),
  _order('o9', 'c-elan', cents: 30000, wanted: '2026-12-09', delivery: 'none', open: true, late: true),
  _order('o8', 'c-bo', status: 'invoiced', cents: 10000, wanted: '2026-12-08', delivery: 'partial', open: true, project: 'p-1'),
  _order('o7', 'c-lumi', status: 'cancelled', cents: 70000),
  _order('o6', 'c-bo', cents: 9000, currency: 'USD', wanted: '2026-12-03', delivery: 'complete'),
  _order('o5', 'c-elan', status: 'draft'),
  _order('o4', 'c-lumi', status: 'draft', wanted: '2026-12-05'),
  _order('o3', 'c-lumi', cents: 20000, delivery: 'partial', open: true, late: true, type: 'project', project: 'p-1'),
  _order('o2', 'c-bo', cents: 5000, currency: 'USD'),
  _order('o1', 'c-elan', status: 'invoiced', cents: 20000),
];

SalesListPage<CustomerOrderRow> _page(SalesListQuery query, {Map<String, Object?>? after, int limit = 50}) =>
    orderPageOf(_all, query, after: after, limit: limit, known: (names: _names, currency: 'EUR'));

/// The orders [query] finds, read two at a time to the last one.
String _walk(SalesListQuery query) {
  final found = <String>[];
  Map<String, Object?>? after;
  do {
    final page = _page(query, after: after, limit: 2);
    found.addAll([for (final row in page.rows) row.id]);
    after = page.next;
  } while (after != null);
  return found.join(' ');
}

void main() {
  test('without a question every order comes, newest first, and none twice', () {
    expect(_walk(const SalesListQuery()), 'o10 o9 o8 o7 o6 o5 o4 o3 o2 o1');
    final page = _page(const SalesListQuery(), limit: 2);
    expect((page.rows.length, page.matched, page.next == null), (2, 10, false));
    expect(_page(const SalesListQuery(), limit: 10).next, isNull);
  });

  group('each filter finds over all of them, whatever page is read:', () {
    for (final (name, query, found) in const [
      ('drafts', SalesListQuery(status: 'draft'), 'o5 o4'),
      ('confirmed', SalesListQuery(status: 'confirmed'), 'o10 o9 o6 o3 o2'),
      ('invoiced', SalesListQuery(status: 'invoiced'), 'o8 o1'),
      ('cancelled', SalesListQuery(status: 'cancelled'), 'o7'),
      ('returns', SalesListQuery(type: 'return'), 'o10'),
      ('project orders', SalesListQuery(type: 'project'), 'o3'),
      ('goods to deliver', SalesListQuery(standing: 'to-deliver'), 'o9 o8 o3'),
      ('delivered in part', SalesListQuery(standing: 'part-delivered'), 'o8 o3'),
      ('late', SalesListQuery(standing: 'late'), 'o9 o3'),
      ('late and invoiced', SalesListQuery(standing: 'late', status: 'invoiced'), ''),
      ('a name, whatever its accents', SalesListQuery(text: 'ÉLAN'), 'o9 o5 o1'),
      ('a name and a state', SalesListQuery(text: 'elan', status: 'invoiced'), 'o1'),
      ('a number', SalesListQuery(text: 'ord-7'), 'o7'),
      ('nobody', SalesListQuery(text: 'nobody'), ''),
      ('two customers', SalesListQuery(customerIds: ['c-bo', 'c-elan']), 'o9 o8 o6 o5 o2 o1'),
      ('no customer', SalesListQuery(customerIds: []), ''),
      ('a project', SalesListQuery(projectId: 'p-1'), 'o8 o3'),
      ('a project without orders', SalesListQuery(projectId: 'p-3'), ''),
      ('a text of blanks', SalesListQuery(text: ' '), 'o10 o9 o8 o7 o6 o5 o4 o3 o2 o1'),
    ]) {
      test(name, () {
        expect(_walk(query), found);
        expect(_page(query, limit: 1).matched, found.isEmpty ? 0 : found.split(' ').length);
      });
    }
  });

  group('each column sorts over all of them, an order without the value last both ways:', () {
    for (final (sort, up, down) in const [
      ('number', 'o1 o2 o3 o4 o5 o6 o7 o8 o9 o10', 'o10 o9 o8 o7 o6 o5 o4 o3 o2 o1'),
      ('customer', 'o9 o5 o1 o10 o7 o4 o3 o8 o6 o2', 'o8 o6 o2 o10 o7 o4 o3 o9 o5 o1'),
      ('wanted-by', 'o6 o4 o8 o9 o10 o7 o5 o3 o2 o1', 'o10 o9 o8 o4 o6 o7 o5 o3 o2 o1'),
      ('total', 'o10 o2 o6 o8 o3 o1 o9 o7 o5 o4', 'o7 o9 o3 o1 o8 o6 o2 o10 o5 o4'),
    ]) {
      test(sort, () {
        expect(_walk(SalesListQuery(sort: sort)), up);
        expect(_walk(SalesListQuery(sort: sort, descending: true)), down);
      });
    }

    test('every column the table can sort is known, and no other', () {
      for (final sort in const ['number', 'type', 'customer', 'state', 'delivery', 'payment', 'wanted-by', 'ships-on', 'total']) {
        expect(_walk(SalesListQuery(sort: sort)).split(' '), hasLength(10), reason: sort);
      }
      expect(() => _page(const SalesListQuery(sort: 'colour')), throwsArgumentError);
      expect(() => _page(const SalesListQuery(standing: 'soon')), throwsArgumentError);
    });
  });

  test('the sums are kept for each currency, and an order without an amount is in none', () {
    final page = _page(const SalesListQuery(), limit: 1);
    expect(page.totals, {'EUR': 151000, 'USD': 14000});
    expect(page.withoutTotal, 2);
    expect(_page(const SalesListQuery(customerIds: ['c-bo'])).totals, {'EUR': 10000, 'USD': 14000});
    expect(_page(const SalesListQuery(status: 'draft')).totals, isEmpty);
    expect(_page(const SalesListQuery(status: 'draft')).rows.map((r) => r.totals), everyElement(isNull));
  });

  test('the chips hold the numbers of all while one is chosen, and those of a text, a type and a customer', () {
    const all = {'draft': 2, 'confirmed': 5, 'invoiced': 2, 'cancelled': 1, 'to-deliver': 3, 'part-delivered': 2, 'late': 2};
    expect(_page(const SalesListQuery(status: 'cancelled', standing: 'late'), limit: 1).counts, all);
    expect(_page(const SalesListQuery(status: 'draft', text: 'élan')).counts,
        {'draft': 1, 'confirmed': 1, 'invoiced': 1, 'cancelled': 0, 'to-deliver': 1, 'part-delivered': 0, 'late': 1});
    expect(_page(const SalesListQuery(type: 'sales', customerIds: ['c-lumi'])).counts,
        {'draft': 1, 'confirmed': 0, 'invoiced': 0, 'cancelled': 1, 'to-deliver': 0, 'part-delivered': 0, 'late': 0});
  });

  test('a page goes on where the one before ended, also when that order is gone', () {
    final first = _page(const SalesListQuery(), limit: 3);
    final left = [for (final o in _all) if (o.id != first.rows.last.id) o];
    final next = orderPageOf(left, const SalesListQuery(), after: first.next, limit: 2);
    expect(next.rows.map((r) => r.id), isNot(contains(anyOf([for (final r in first.rows) r.id]))));
  });

  test('the quotes: an offer past its day is in no chip, and each column sorts', () {
    final all = [
      _quote('5', 'sent', cents: 500, expired: true, until: '2026-12-02'),
      _quote('4', 'draft'),
      _quote('3', 'accepted', cents: 300, until: '2026-12-20'),
      _quote('2', 'sent', cents: 900, until: '2027-01-05'),
      _quote('1', 'converted', cents: 100),
    ];
    String ids(SalesListQuery q) => [for (final r in quotePageOf(all, q, known: (names: _names, currency: 'EUR')).rows) r.id].join(' ');
    final page = quotePageOf(all, const SalesListQuery(status: 'sent'));
    expect(page.counts, {'draft': 1, 'sent': 1, 'accepted': 1});
    expect(page.totals, {'EUR': 900});
    expect(page.matched, 1);
    expect(ids(const SalesListQuery(text: 'FILS')), '5 4 3 2 1');
    expect(ids(const SalesListQuery(sort: 'total')), '1 3 5 2 4');
    expect(ids(const SalesListQuery(sort: 'total', descending: true)), '2 5 3 1 4');
    expect(ids(const SalesListQuery(sort: 'valid-until')).split(' ').take(3), ['5', '3', '2']);
  });
}
