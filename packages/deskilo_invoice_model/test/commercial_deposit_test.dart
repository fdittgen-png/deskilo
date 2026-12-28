// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit part of a line: read leniently, written back unchanged, and what it makes of the document.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:test/test.dart';

import 'support/deposit_documents.dart';

/// The deposit part of a line that carries [member].
InvoiceLine _line(Object? member) => depositLine('l1', 'Line', (rate: 20, net: 1000, tax: 200), deposit: member);

void main() {
  test('a line that asks for a deposit says so, and for what', () {
    final line = _line({'role': 'asked', 'for': 'service'});
    expect((line.deposit?.role, line.deposit?.asksFor, line.deposit?.invoiceId), (DepositRole.asked, 'service', ''));
    expect((line.asksDeposit, line.deductsDeposit), (true, false));
  });

  test('the pair of a part paid in advance at another rate: one line takes back, the other is stated', () {
    final [sold, off, paid, deducted] = finalInvoiceAfterRateChange().lines;
    expect([for (final l in [sold, off, paid, deducted]) (l.takesBack, l.restatesPaidPart, l.deductsDeposit)],
        [(false, false, false), (true, true, false), (false, true, false), (true, false, true)]);
    expect((off.exactFacts?.unitPrice.amount.text, off.deposit?.invoiceId), ('-120', depositInvoiceId));
    expect([for (final l in [off, paid, deducted]) l.dueAtDelivery], everyElement(isTrue), reason: 'the deposit was for goods');
    final stated = finalInvoiceAfterRateChange().statedLines;
    expect((stated.supplies.length, stated.money.length), (4, 0), reason: 'no line of the pair is money');
  });

  test('a line that takes a deposit off names its invoice and may have a price below zero', () {
    final line = finalInvoice(oneRateGoods, oneRateDeposit).lines.last;
    expect(line.exactFacts?.unitPrice.amount.text, '-1121.04');
    expect((line.deposit?.role, line.deposit?.invoiceId), (DepositRole.deducted, depositInvoiceId));
  });

  test('a price below zero on any other line stays unread', () {
    for (final member in [null, {'role': 'asked', 'for': 'goods'}, {'role': 'given'}]) {
      final line = depositLine('l1', 'Line', (rate: 20, net: -1000, tax: -200), deposit: member);
      expect(line.unsupportedFacts?.field, 'unit_price', reason: '$member');
    }
  });

  test('what this app does not know is no deposit, never an error, and is written back unchanged', () {
    for (final member in <Object>[
      {'role': 'given', 'for': 'goods', 'more': 1},
      {'for': 'goods'},
      {'role': 7},
      'yes',
      <Object?>[],
    ]) {
      final line = _line(member);
      expect(line.exactFacts, isNotNull, reason: '$member');
      expect((line.asksDeposit, line.deductsDeposit), (false, false), reason: '$member');
      expect(line.exactFacts!.toJson()['deposit'], member);
    }
  });

  test('a line without the part is written back without it', () {
    expect(_line(null).exactFacts!.toJson().containsKey('deposit'), isFalse);
  });

  test('the document: a deposit invoice, a final invoice, and the credit note of each', () {
    final deposit = depositInvoice(oneRateDeposit);
    final last = finalInvoice(oneRateGoods, oneRateDeposit);
    expect([deposit.isDepositInvoice, deposit.deductedInvoiceIds], [true, isEmpty]);
    expect([last.isDepositInvoice, last.deductedInvoiceIds], [false, [depositInvoiceId]]);
    for (final credit in [creditNoteOf(deposit), creditNoteOf(last)]) {
      expect([credit.isCreditNote, credit.isDepositInvoice, credit.deductedInvoiceIds], [true, false, isEmpty]);
    }
  });

  test('two rates name the deposit invoice once', () {
    expect(finalInvoice(twoRateGoods, twoRateDeposit).deductedInvoiceIds, [depositInvoiceId]);
  });

  test('a credit note of a total of zero is a credit note', () {
    final credit = creditNoteOf(finalInvoice(oneRateDeposit, oneRateDeposit));
    expect((credit.totalCents, credit.isCreditNote), (0, true));
    expect(credit.copyWith(creditOfInvoiceId: null).isCreditNote, isFalse);
  });

  test('the lines a credit note takes together: the three of a paid part that kept its rate, each other line alone', () {
    final kept = creditableLines(finalInvoiceAfterRateChange(), const []);
    final ids = {for (final l in kept) l.line.commercialLineId!};
    expect(ids, {'goods-0', 'off-0', 'paid-0', 'deducted-0'});
    for (final line in kept) {
      final id = line.line.commercialLineId!;
      expect(creditedTogether(line, kept), id == 'goods-0' ? {id} : ids.difference({'goods-0'}), reason: id);
    }
    final plain = creditableLines(finalInvoice(oneRateGoods, oneRateDeposit), const []);
    expect([for (final line in plain) creditedTogether(line, plain)], everyElement(hasLength(1)));
  });
}
