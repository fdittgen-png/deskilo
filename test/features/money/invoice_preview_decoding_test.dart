// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2585 — preview_invoice is decoded strictly: no fabricated empty invoice,
// zero total, or truncated money.
import 'package:deskilo/features/money/data/invoice_preview_decoder.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final shape = throwsA(isA<JsonShapeException>());

  Map<String, Object?> line({
    Object? kind = 'subscription',
    Object? label = 'Plan',
    Object? quantity = 1,
    Object? amount = 1500,
    Object? percent = 20,
  }) =>
      {
        'kind': kind,
        'label': label,
        'quantity': quantity,
        'amount_cents': amount,
        'vat_percent': percent,
      };

  test('a present empty list and a total of 0 are valid', () {
    final p = decodeInvoicePreview({'lines': <Object?>[], 'total_cents': 0});
    expect(p.lines, isEmpty);
    expect(p.totalCents, 0);
  });

  test('lines and total decode exactly, in order', () {
    final p = decodeInvoicePreview({
      'lines': [
        line(),
        line(kind: 'overage', label: '', quantity: 3, amount: 450),
      ],
      'total_cents': 1950,
    });
    expect(p.lines.map((l) => l.kind), ['subscription', 'overage']);
    expect(p.lines.map((l) => l.quantity), [1, 3]);
    expect(p.lines.map((l) => l.amountCents), [1500, 450]);
    expect(p.lines.first.label, 'Plan');
    expect(p.totalCents, 1950);
  });

  test('a credit preview (negative amounts) stays valid', () {
    final p = decodeInvoicePreview({
      'lines': [line(kind: 'adjustment', amount: -2000)],
      'total_cents': -2000,
    });
    expect(p.totalCents, -2000);
    expect(p.lines.single.amountCents, -2000);
  });

  test('an integral double from a JSON codec is accepted', () {
    final p = decodeInvoicePreview({
      'lines': [line(amount: 1500.0)],
      'total_cents': 1500.0,
    });
    expect(p.totalCents, 1500);
  });

  test('who left and still owes the month: the last day, the part that may be invoiced, and a bill not read', () {
    final month = decodeMonthPreviews({
      'members': <Object?>[],
      'left': [
        {'member_id': 'a', 'name': 'Anna Berg', 'until': '2026-11-14', 'kind': 'full', 'lines': [line()], 'total_cents': 1500},
        {'member_id': 'b', 'name': 'Ben Holm', 'until': null, 'kind': 'usage', 'failed': true},
      ],
    });
    expect([for (final l in month.left) (l.memberId, l.name, l.until, l.kind, l.bill?.totalCents)], [
      ('a', 'Anna Berg', DateTime(2026, 11, 14), InvoiceKind.full, 1500),
      ('b', 'Ben Holm', null, InvoiceKind.usage, null),
    ]);
    expect(() => decodeMonthPreviews({'members': <Object?>[], 'left': 'x'}), shape);
  });

  test('the month: who has a bill, who failed, and a malformed bill that fails its own person only', () {
    final month = decodeMonthPreviews({
      'members': [
        {'member_id': 'a', 'lines': [line()], 'total_cents': 1500},
        {'member_id': 'b', 'failed': true},
        {'member_id': 'c', 'lines': 'x', 'total_cents': 0},
      ],
    });
    expect(month.bills.keys, ['a']);
    expect(month.bills['a']!.totalCents, 1500);
    expect(month.failed, {'b', 'c'});
    expect(month.left, isEmpty, reason: 'a server from before names nobody who left');
    final nobody = decodeMonthPreviews({'members': <Object?>[]});
    expect(nobody.bills, isEmpty);
    expect(nobody.failed, isEmpty);
  });

  test('the month: an answer that does not say who is in it refuses', () {
    expect(() => decodeMonthPreviews(null), shape);
    expect(() => decodeMonthPreviews(<String, Object?>{}), shape);
    expect(() => decodeMonthPreviews({'members': null}), shape);
    expect(() => decodeMonthPreviews({'members': [null]}), shape);
    expect(
      () => decodeMonthPreviews({
        'members': [
          {'lines': <Object?>[], 'total_cents': 0},
        ],
      }),
      shape,
    );
  });

  test('a missing, null or wrong-type lines/total refuses', () {
    expect(() => decodeInvoicePreview({'total_cents': 0}), shape);
    expect(() => decodeInvoicePreview({'lines': null, 'total_cents': 0}), shape);
    expect(() => decodeInvoicePreview({'lines': <Object?>[]}), shape);
    expect(
      () => decodeInvoicePreview({'lines': <Object?>[], 'total_cents': null}),
      shape,
    );
    expect(() => decodeInvoicePreview({'lines': <String, Object?>{}, 'total_cents': 0}), shape);
    expect(() => decodeInvoicePreview({'lines': 'x', 'total_cents': 0}), shape);
    expect(
      () => decodeInvoicePreview({'lines': <Object?>[], 'total_cents': '100'}),
      shape,
    );
    expect(() => decodeInvoicePreview(null), shape);
    expect(() => decodeInvoicePreview(<Object?>[]), shape);
  });

  test('fractional or unsafe minor units are rejected, not truncated', () {
    expect(
      () => decodeInvoicePreview({'lines': <Object?>[], 'total_cents': 10.5}),
      shape,
    );
    expect(
      () => decodeInvoicePreview({'lines': [line(amount: 99.9)], 'total_cents': 99}),
      shape,
    );
    expect(
      () => decodeInvoicePreview({
        'lines': <Object?>[],
        'total_cents': 1e300,
      }),
      shape,
    );
    expect(
      () => decodeInvoicePreview({
        'lines': <Object?>[],
        'total_cents': double.nan,
      }),
      shape,
    );
    expect(
      () => decodeInvoicePreview({
        'lines': <Object?>[],
        'total_cents': 9007199254740993.0,
      }),
      shape,
    );
  });

  test('a line missing a required field or with a wrong type refuses', () {
    Object? decode(Map<String, Object?> l) =>
        decodeInvoicePreview({'lines': [l], 'total_cents': 0});
    expect(() => decode(line(kind: null)), shape);
    expect(() => decode(line(kind: 4)), shape);
    expect(() => decode(line(quantity: null)), shape);
    expect(() => decode(line(quantity: 1.5)), shape);
    expect(() => decode(line(amount: null)), shape);
    expect(() => decode(line(amount: '1500')), shape);
    expect(() => decode(line(label: 9)), shape);
    // 0182 (#1917): the rate is on every line the server emits; none is 0 %.
    expect(() => decode({...line()}..remove('vat_percent')), shape);
    expect(() => decode(line(percent: null)), shape);
    expect(() => decode(line(percent: '20')), shape);
    expect(() => decodeInvoicePreview({'lines': ['x'], 'total_cents': 0}), shape);
  });

  test('an unlabelled line keeps an empty label; an explicit 0 % stays 0 %', () {
    final p = decodeInvoicePreview({
      'lines': [
        line(label: null, percent: 0),
        line(),
      ],
      'total_cents': 3000,
    });
    expect(p.lines.first.label, '');
    expect(p.lines.first.vatPercent, 0);
    expect(p.lines.last.vatPercent, 20);
  });
}
