// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When a second attempt to state the VAT of a bill is the same request, and when it is a new one.
import 'package:deskilo/features/money/application/state_purchase_tax.dart';
import 'package:deskilo/features/money/domain/purchase_tax_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'purchase_tax_kit.dart';

/// 20 % of 120.00, all of it deductible, as the sheet states it first; a test changes one word of it.
PurchaseTaxStatement _line({double rate = 20, int tax = 2000, int share = 2000, bool? service = false}) =>
    (lineNo: 1, ratePercent: rate, taxCents: tax, deductibleCents: share, isService: service);

void main() {
  late TaxesUnderTest taxes;
  late StatePurchaseTax state;
  final day = DateTime(2026, 5, 4);

  setUp(() {
    taxes = TaxesUnderTest(purchasesWithoutDocument().taxes)..failSave = StateError('offline');
    state = StatePurchaseTax(taxes);
  });

  /// Tries to state [lines] while the server does not answer, and gives the id the attempt was sent under.
  Future<String> attempt(List<PurchaseTaxStatement> lines, {String ws = 'ws', String bill = 'B', DateTime? date}) async {
    await expectLater(state(ws, bill, lines, date: date), throwsStateError);
    return taxes.requests.last;
  }

  test('the same statement keeps its request, in a list and a date built anew', () async {
    final first = await attempt([_line()], date: day);
    expect(await attempt([_line()], date: DateTime(2026, 5, 4)), first);
  });

  test('a changed rate, VAT, share, service or date is a new request', () async {
    final ids = [
      await attempt([_line()], date: day),
      await attempt([_line(rate: 10)], date: day),
      await attempt([_line(tax: 1999)], date: day),
      await attempt([_line(share: 1000)], date: day),
      await attempt([_line(service: true)], date: day),
      await attempt([_line(service: null)], date: day),
      await attempt([_line(service: null)], date: DateTime(2026, 5, 5)),
      await attempt([_line(service: null)]),
      await attempt([_line(service: null), _line(service: null)]),
    ];
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('two bills are two requests even where their names read the same in a row', () async {
    final first = await attempt([_line()], ws: 'a b', bill: 'c');
    expect(await attempt([_line()], ws: 'a', bill: 'b c'), isNot(first));
  });

  test('a list the caller changes after the attempt is another statement', () async {
    final lines = [_line()];
    final first = await attempt(lines);
    lines[0] = _line(rate: 10);
    expect(await attempt(lines), isNot(first));
  });
}
