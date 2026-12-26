// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The deposit invoice a final invoice names, found in the archive by its id: found, not there, archive not read.
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo/core/trace/referenced_invoice_unknown.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../packages/deskilo_invoice_model/test/support/deposit_documents.dart';

void main() {
  final deposit = depositInvoice(oneRateDeposit);
  final last = finalInvoice(oneRateGoods, oneRateDeposit);

  /// The number and date of each invoice [cited].
  List<(String, DateTime)> named(List<PrecedingInvoice> cited) => [for (final p in cited) (p.number, p.issuedAt)];

  test('the final invoice names its deposit invoice with number and date', () async {
    final expected = [('INV-2026-0001', DateTime(2026, 12, 1))];
    expect(named(depositInvoicesOf(last, [last, deposit])), expected);
    expect(named(await depositInvoicesForSend(last, () async => [last, deposit])), expected);
  });

  test('a deposit invoice that is not there is refused, as is an archive that was not read', () async {
    for (final archive in [null, <Invoice>[], [last]]) {
      expect(() => depositInvoicesOf(last, archive), throwsA(isA<ReferencedInvoiceUnknown>()));
    }
    await expectLater(depositInvoicesForSend(last, () async => [last]), throwsA(isA<ReferencedInvoiceUnknown>()));
  });

  test('any other document names none and never waits for the archive', () async {
    for (final invoice in [deposit, creditNoteOf(last), creditNoteOf(deposit)]) {
      expect(depositInvoicesOf(invoice, null), isEmpty);
      expect(await depositInvoicesForSend(invoice, () => throw StateError('read')), isEmpty);
    }
  });

  test('a credit note keeps naming the invoice it credits', () {
    expect(precedingInvoiceOf(creditNoteOf(last), [deposit, last])?.number, 'INV-2026-0002');
  });
}
