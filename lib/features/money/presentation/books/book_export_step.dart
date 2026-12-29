// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The last step of the books: the files of the year, each with why it cannot
// be made and the step that puts it right.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../application/generic_journal_export.dart';
import '../../domain/accounting_format.dart' show ExportKind;
import '../../providers/book_profile_providers.dart';
import '../../providers/books_page_providers.dart';
import '../../providers/money_providers.dart';
import '../accounting_export.dart';
import '../accounting_export_fec.dart' show exportFormatsOf;
import '../accounting_export_refusals.dart';
import '../accounting_export_till_sales.dart';
import '../invoice_actions.dart' show watchWorkspaceTaxReference;
import '../widgets/accounting_export_sheet.dart';

/// The formats of the business's country for the year of its latest document.
class BookExportStep extends ConsumerStatefulWidget {
  const BookExportStep({super.key, required this.workspaceId, required this.country, required this.onFix});

  final String workspaceId;

  /// The business's country, whose formats are listed.
  final String country;

  /// Opens the step that fixes a refused format.
  final ValueChanged<BookStep> onFix;

  @override
  ConsumerState<BookExportStep> createState() => _BookExportStepState();
}

/// Keeps the month the person chose for the French sales report until they make the file.
class _BookExportStepState extends ConsumerState<BookExportStep> {
  DateTime? _reportMonth;

  @override
  Widget build(BuildContext context) {
    final BookExportStep(:workspaceId, :country, :onFix) = widget;
    final l10n = context.l10n;
    // settled: a file of the books never holds the invoices of the business open before
    final standIn = readsStandIn(
      ref,
      [invoicesProvider, bookProfilesProvider, bookYearCheckProvider(workspaceId)],
      settled: true,
    );
    if (standIn != null) return standIn;
    final reference = watchWorkspaceTaxReference(ref);
    final invoices = ref.watch(shownInvoicesProvider).settled!;
    if (invoices.isEmpty) {
      return Text(l10n.invoiceAccountingExportEmpty, key: const ValueKey('books-export-empty'));
    }
    if (reference == null) return Text(l10n.accountingExportContextNotReady);
    final year = invoices.map((i) => i.issuedAt.year).reduce((a, b) => a > b ? a : b);
    final formats = exportFormatsOf(ref, country, reference: reference);
    final refusals = formatRefusals(
      formats,
      journalRefusalOf(context, ref.watch(bookYearCheckProvider(workspaceId)).settled),
      country: country,
      hasLocalBook: localBookOf(ref.watch(bookProfilesProvider).settled!, year) != null,
      opens: (fix) => openExportFix(context, fix),
    );
    return ListView(
      children: [
        Text(l10n.booksExportYear('$year'), style: Theme.of(context).textTheme.titleMedium),
        ExportTillSales(workspaceId: workspaceId, year: year, invoices: invoices, formats: formats),
        for (final f in formats)
          AccountingFormatTile(
            format: f,
            below: f.kind == ExportKind.frEReporting
                ? SalesReportMonth(workspaceId: workspaceId, invoices: invoices, onMonth: (month) => _reportMonth = month)
                : null,
            refusal: refusals[f.id],
            // a step of this page is chosen here; any other place is a page of its own
            onFix: (fix) => switch (fix.step) {
              final step? => onFix(step),
              null => unawaited(context.push(fix.route!)),
            },
            onChosen: () => unawaited(exportAccountingFile(context, ref, invoices, label: '$year', format: f, reportMonth: _reportMonth)),
          ),
      ],
    );
  }
}
