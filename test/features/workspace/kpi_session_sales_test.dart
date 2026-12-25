// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The amounts of the classes, as the app asks for them and reads them: they stay beside each other, what no class can
// carry is named, and an answer that lacks an amount is refused whole and never read as 0.
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

/// The answer of the server for the reference week, by service.
Map<String, Object?> _week() => {
  'currencies': [
    {
      'currency': 'GBP',
      'invoiced_minor': 71900,
      'received_minor': 66000,
      'value_minor': 66000,
      'not_used_minor': 0,
      'not_allocated_minor': 5900,
      'parts': [
        {'key': 'yoga', 'name': 'Yoga', 'invoiced_minor': 66000, 'received_minor': 66000, 'value_minor': 66000},
        {'key': 'not_allocated', 'name': '', 'invoiced_minor': 5900, 'received_minor': 0, 'value_minor': 0},
      ],
    },
  ],
};

void main() {
  test('they are asked of their own function, for the exact period', () {
    final from = DateTime.utc(2026, 11, 8, 23), to = DateTime.utc(2026, 11, 15, 23);
    final sales = BiBatchRequest.sessionSales(key: 'k', from: from, to: to);
    expect(sales.toJson(), containsPair('function', sessionSalesFunction));
    expect(sales.identity, isNot(BiBatchRequest.sessions(key: 'k', from: from, to: to).identity));
  });

  test('the three amounts are read beside each other, with what is not allocated', () {
    final gbp = sessionSalesFromJson(_week()).single;
    expect(gbp.whole, (invoiced: 71900, received: 66000, value: 66000));
    expect(gbp.notAllocatedMinor, 5900);
    expect(gbp.parts.last.key, 'not_allocated');
    expect(gbp.parts.fold<int>(0, (sum, p) => sum + p.amounts.invoiced), gbp.whole.invoiced);
  });

  test('an answer without an amount is refused, never read as 0', () {
    final json = _week();
    ((json['currencies']! as List).single as Map).remove('value_minor');
    expect(() => sessionSalesFromJson(json), throwsA(isA<JsonShapeException>()));
  });
}
