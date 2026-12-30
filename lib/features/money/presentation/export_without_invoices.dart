// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files of a year in which only the till sold: which of them are made from invoices and so would hold none of its sales, and
// what a page says while the till cannot be read.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/accounting_format.dart';
import 'accounting_export_refusals.dart';

/// The files that hold invoices with their payments and nothing else: without an invoice they would be a header that looks
/// finished.
const _invoicesOnly = {ExportKind.xeroInvoices, ExportKind.saft, ExportKind.saftPortugal, ExportKind.sage};

/// Whether [format] is written from the documents and so holds no sale of the till. The accountant's list has lines for the
/// till's closed days and the French sales report has its sales; with a book ([hasLocalBook]) most files are written from that.
bool holdsNoTillSale(AccountingFormat format, {required bool hasLocalBook}) => switch (format.kind) {
  ExportKind.accountantCsv || ExportKind.frEReporting => false,
  _ => switch (format.sources.posting) {
    ExportPosting.none => true,
    ExportPosting.whenLocalBook => !hasLocalBook,
    ExportPosting.only => false,
  },
};

/// What the rows of [formats] say in [year]: [refusals] as they are, and where none of [invoices] is of that year, for each file
/// made from invoices that it would hold no sale. One that holds nothing else cannot be made; the others are made, with that said.
({Map<String, FormatRefusal> refusals, Map<String, String> notes}) saidWithoutInvoices(
  AppLocalizations l10n,
  List<AccountingFormat> formats,
  Map<String, FormatRefusal> refusals, {
  required List<Invoice> invoices,
  required int year,
  required bool hasLocalBook,
}) {
  if (invoices.any((i) => i.issuedAt.year == year)) return (refusals: refusals, notes: const {});
  final why = l10n.exportNoInvoiceInYear('$year');
  final empty = formats.where((f) => holdsNoTillSale(f, hasLocalBook: hasLocalBook));
  return (
    refusals: {
      for (final f in empty)
        if (_invoicesOnly.contains(f.kind)) f.id: (why: why, fix: null),
      ...refusals,
    },
    notes: {
      for (final f in empty)
        if (!_invoicesOnly.contains(f.kind) && !refusals.containsKey(f.id)) f.id: why,
    },
  );
}

/// Says that the till could not be read, with a way to try again. With a [year] the files of its invoices follow; without one
/// nobody knows whether there is anything to export.
class ExportTillUnread extends StatelessWidget {
  const ExportTillUnread({required this.error, required this.onRetry, this.year, super.key});

  final Object error;
  final VoidCallback onRetry;

  /// The year of the latest invoice, whose files are offered.
  final int? year;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        switch (year) {
          final year? => Text(context.l10n.exportTillYearUnread('$year'), key: const ValueKey('export-till-year-unread')),
          null => Text(context.l10n.exportTillUnread, key: const ValueKey('export-till-unread')),
        },
        ReadFailureBanner(error: error, retryKey: const ValueKey('export-till-retry'), onRetry: onRetry),
      ],
    ),
  );
}
