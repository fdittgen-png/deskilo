// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5291 -- the country an invoice was issued from, as the invoice stored it: the one answer the invoice screen, the
// printed document and the export read (split from #5113).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

/// The issuer country of [invoice], upper-cased: [storedIssuerCountry], else [businessCountry] for a draft or a
/// document that stored none (the server's `invoice_issuer_country` falls back the same way).
///
/// An invoice that stored a country keeps it: a later change of the business's country changes nothing that the
/// screen shows, the document prints or the export writes.
String invoiceIssuerCountry(Invoice invoice, {required String businessCountry}) =>
    switch (storedIssuerCountry(invoice)) {
      '' => businessCountry.trim().toUpperCase(),
      final stored => stored,
    };

/// The country [invoice] stored as its issuer's, upper-cased: the seller country its legal snapshot froze at issue
/// (`member_issuer_country` fed it: the member's site abroad, else the business), else its seller party's; '' when it
/// stored neither.
String storedIssuerCountry(Invoice invoice) {
  for (final country in [invoice.legalClauses?.sellerCountry ?? '', invoice.sellerParty?.country ?? '']) {
    final code = country.trim().toUpperCase();
    if (code.isNotEmpty) return code;
  }
  return '';
}
