// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import 'commercial_deposit.dart';
import 'invoice.dart';
import 'invoice_line_commercial.dart';
import 'invoice_structured_line.dart';
import 'national_invoice_rules.dart';
import 'payment_reference_rules.dart';
/// What every invoice-document builder (UBL, CII, FatturaPA) renders from:
/// the invoice with its SNAPSHOT parties, the localized position wording and
/// the payment details. One object instead of a growing argument list — a
/// new document field is added here and in one section of each syntax.
class EInvoiceInput {
  const EInvoiceInput({
    required this.invoice,
    required this.seller,
    required this.buyer,
    required this.lineText,
    this.iban = '',
    this.dueDate,
    this.paymentTerms = '',
    required this.reference,
    required this.paymentReferenceRules,
    required this.nationalRules,
    this.preceding,
    this.deposits = const [],
    this.creditedLineNote,
  });

  final Invoice invoice;
  final InvoiceParty seller;
  final InvoiceParty buyer;

  /// The localized position wording, like the PDF.
  final String Function(InvoiceLine line) lineText;

  /// BT-84, the account the payer must transfer to; '' = omit the group.
  final String iban;

  /// BT-9 — when the money is due (BR-CO-25).
  final DateTime? dueDate;

  /// BT-20 — on what terms the money is due.
  final String paymentTerms;

  /// The tax reference the document is built on: the workspace's own.
  final TaxReferenceSet reference;

  /// #3429 -- the countries whose IBANs a payment slip accepts (QR-IBAN
  /// detection), from the installed payment slip add-ons.
  final PaymentReferenceRules paymentReferenceRules;

  /// #3429 -- the national decisions (exemption code, buyer legal id), from
  /// the installed invoice mentions add-ons.
  final NationalInvoiceRules nationalRules;

  /// #4558 -- BG-3, the invoice a credit note credits: its number (BT-25)
  /// and issue date (BT-26). A credit note of an issued invoice
  /// (`creditOfInvoiceId`) is never built without it.
  final PrecedingInvoice? preceding;

  /// BG-3 of a final invoice: the deposit invoices its lines take off
  /// ([InvoiceDeposit.deductedInvoiceIds]). Kept apart from [preceding], which
  /// makes a document a correction in the national forms.
  final List<PrecedingInvoice> deposits;

  /// #4162 -- the localized BT-127 note a credit-note line carries, naming the
  /// line of [preceding] it credits by its position there ("Credits line 2 of
  /// invoice F-2026-0042"). Asked only for a commercial credit-note line.
  final String Function(int line, String invoiceNumber)? creditedLineNote;
}

/// #4558 -- the invoice a document refers to, as BG-3 states it.
class PrecedingInvoice {
  const PrecedingInvoice({
    required this.number,
    required this.issuedAt,
    this.lineIds = const [],
  });

  /// [original] as a later document cites it.
  factory PrecedingInvoice.of(Invoice original) => PrecedingInvoice(
    number: original.number,
    issuedAt: original.issuedAt,
    lineIds: [
      for (final line in original.lines)
        if (line.amountCents > 0 || line.deductsDeposit) line.commercialLineId ?? '',
    ],
  );

  /// BT-25, the preceding invoice's number.
  final String number;

  /// BT-26, the preceding invoice's issue date.
  final DateTime issuedAt;

  /// #4162 -- the commercial line ids of the invoice's stated lines, in the
  /// order its structured invoice numbers them (BT-126: its positive lines
  /// and those that take a deposit off);
  /// '' for a legacy line.
  final List<String> lineIds;
}

/// #4558 -- a credit note of an issued invoice cites it (BG-3): built
/// without [EInvoiceInput.preceding] it fails loudly; the app refuses it in
/// words before it gets here.
void refuseCreditNoteWithoutPreceding(EInvoiceInput input) {
  if (input.invoice.creditOfInvoiceId != null && input.preceding == null) {
    throw ArgumentError('a credit note cites the invoice it credits (BG-3)');
  }
}

/// A final invoice names every deposit invoice it takes off (BG-3): built
/// without one of them it fails loudly, as a credit note does without the
/// invoice it credits.
void refuseDeductionWithoutDeposit(EInvoiceInput input) {
  if (input.invoice.deductedInvoiceIds.length != input.deposits.length) {
    throw ArgumentError('a final invoice cites the deposit invoices it takes off (BG-3)');
  }
}

/// BT-3, the type of the document: 381 a credit note, 384 a replacement, 386 a
/// deposit invoice where the profile [knowsDeposit], else 380.
String invoiceTypeCodeOf(Invoice invoice, {required bool knowsDeposit}) {
  if (invoice.isCreditNote) return '381';
  if (invoice.replacesNumber.isNotEmpty) return '384';
  return knowsDeposit && invoice.isDepositInvoice ? '386' : '380';
}

/// #4162 -- the BT-127 note of a credit-note line: the line of the preceding
/// invoice it credits, by its position there. Null for any other line. A line
/// that cites what the document cannot name is refused, never stated without
/// its source.
String? creditedLineNoteOf(EInvoiceInput input, StructuredCommercialLine? exact) {
  if (exact == null || exact.creditsLineId.isEmpty) return null;
  final preceding = input.preceding;
  final note = input.creditedLineNote;
  final at = preceding?.lineIds.indexOf(exact.creditsLineId) ?? -1;
  if (preceding == null || note == null || at < 0) {
    throw const CommercialOutputBlocked();
  }
  return note(at + 1, preceding.number);
}
