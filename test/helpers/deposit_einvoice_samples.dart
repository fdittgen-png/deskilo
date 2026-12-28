// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/application/channel_einvoice_xml.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../packages/deskilo_invoice_model/test/support/deposit_documents.dart';

/// What the official validators read of a deposit: the invoice that asks for it, the final invoice that takes it off, the
/// final invoice's credit note, and one whose total is zero because the goods and the deposit cancel out.
Map<String, EInvoiceInput> depositEinvoiceSamples({required InvoiceParty seller, required InvoiceParty buyer}) {
  final deposit = depositInvoice(twoRateDeposit);
  final last = finalInvoice(twoRateGoods, twoRateDeposit);
  final even = finalInvoice(twoRateDeposit, twoRateDeposit);
  final changed = finalInvoiceAfterRateChange();
  final whole = finalInvoiceAtNewRate();
  final received = depositInvoice(twoRateDeposit, receivedOn: '2026-11-27');
  return {
    for (final (name, invoice) in [
      ('deposit', deposit),
      ('deposit-final', last),
      ('deposit-credit-note', creditNoteOf(last)),
      ('deposit-credit-note-zero', creditNoteOf(even)),
      ('deposit-rate-change', changed),
      ('deposit-rate-change-credit-note', creditNoteOf(changed)),
      ('deposit-new-rate-whole', whole),
      ('deposit-received-before', received),
    ])
      name: () {
        // the final invoices have one id: a credit note cites the one it gives back
        final cited = [deposit, if (name.endsWith('zero')) even else if (name.contains('rate-change')) changed else if (name.contains('new-rate')) whole else last];
        final input = depositInput(
          invoice,
          preceding: precedingInvoiceOf(invoice, cited),
          deposits: depositInvoicesOf(invoice, cited),
        );
        return EInvoiceInput(
          invoice: invoice,
          seller: seller,
          buyer: buyer,
          lineText: input.lineText,
          iban: input.iban,
          dueDate: input.dueDate,
          paymentTerms: input.paymentTerms,
          reference: input.reference,
          paymentReferenceRules: input.paymentReferenceRules,
          nationalRules: input.nationalRules,
          preceding: input.preceding,
          deposits: input.deposits,
          creditedLineNote: input.creditedLineNote,
        );
      }(),
  };
}
