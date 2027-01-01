// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5850 -- until [exportsRightSince] the files written from the documents took a deposit that an invoice takes off, and a
// cancelled rental given back with its VAT, for a payment, and the payments of a month without charges for a sale taken
// back. What was handed out stays as it is, so the page of the exports names those files for the accountant.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'accounting_export_formats.dart';

/// The first moment from which every file is written with the repair.
final DateTime exportsRightSince = DateTime.utc(2027, 1, 2);

/// Whether the files of that time state [invoice] wrongly.
bool _wasMisstated(Invoice invoice) {
  final supplies = invoice.bookedLines.supplies;
  if (supplies.any((line) => line.deductsDeposit || line.takesBack)) return true;
  if (invoice.reversesSale) return false;
  return supplies.any((line) => line.amountCents.isNegative) || invoice.isCreditNote && supplies.isEmpty;
}

/// Those of [exports] that hold an invoice they state wrongly. [issuedIn] gives the invoices of a file; a year that
/// [keepsBook] has its files written from that book, which was right.
List<BookExport> misstatedExports(
  List<BookExport> exports, {
  required List<Invoice> Function(BookExport export) issuedIn,
  required bool Function(int year) keepsBook,
}) => [
  for (final e in exports)
    if (e.exportedAt.isBefore(exportsRightSince) &&
        switch (sourcesOf(e.formatId).posting) {
          ExportPosting.none => true,
          ExportPosting.whenLocalBook => !keepsBook(e.to.year),
          ExportPosting.only => false,
        } &&
        issuedIn(e).any(_wasMisstated))
      e,
];
