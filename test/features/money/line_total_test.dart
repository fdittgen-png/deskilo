// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What one line of a quote, an order or an invoice comes to while it is written.
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/quotes/quote_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// A line of [quantity] at [price], a price for [base] units.
StandaloneLine _line(String quantity, String price, {String base = '1', bool gross = false}) => StandaloneLine(
  description: 'Consulting',
  quantity: quantity,
  unitCode: 'day',
  unitLabel: 'day',
  unitPrice: price,
  baseQuantity: base,
  grossPrice: gross,
);

void main() {
  test('two days at 450.00 are 900.00, whether the price is before VAT or includes it', () {
    expect(quoteLineNetMinor(_line('2', '450.00'), 'EUR'), 90000);
    expect(quoteLineNetMinor(_line('2', '450.00', gross: true), 'EUR'), 90000);
  });

  test('a price less a discount counts to its last digit', () {
    // 450.00 less 12.5 percent
    expect(quoteLineNetMinor(_line('2', '393.75'), 'EUR'), 78750);
  });

  test('a price for a hundred pieces is shared out over them', () {
    expect(quoteLineNetMinor(_line('250', '4.10', base: '100'), 'EUR'), 1025);
  });

  test('a price finer than a cent is rounded once, at the end, halves away from zero', () {
    expect(quoteLineNetMinor(_line('1000', '0.0345'), 'EUR'), 3450);
    // as a binary fraction 1.005 is a little less, and would lose the cent
    expect(quoteLineNetMinor(_line('1', '1.005'), 'EUR'), 101);
  });

  test('a currency without cents counts in its own unit', () {
    expect(quoteLineNetMinor(_line('3', '500'), 'JPY'), 1500);
  });

  test('a line that lacks a part comes to nothing yet', () {
    expect(quoteLineNetMinor(_line('', '450.00'), 'EUR'), isNull);
    expect(quoteLineNetMinor(_line('2', ''), 'EUR'), isNull);
    expect(quoteLineNetMinor(_line('two', '450.00'), 'EUR'), isNull);
  });
}
