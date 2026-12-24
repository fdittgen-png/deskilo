// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French e-reporting file of one accounting export run (#2358): the month
// of the latest invoice, transactions on the invoice date, payments on
// receipts (the French default) unless the workspace opted for the débits.
import '../../../core/time/workspace_time.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../application/jurisdiction/installed_vat_filings.dart';
import '../domain/fr_ereporting.dart';
import 'accounting_export_refusals.dart';
import 'accounting_export_run.dart';
import 'fr_ereporting_blocked_text.dart';
import 'vat_report_actions.dart';

extension EReportingAccountingExports on AccountingExportRun {
  Future<void> frEReportingExport() async {
    final last = invoices
        .map((i) => i.issuedAt)
        .reduce((a, b) => a.isAfter(b) ? a : b);
    final month = WorkspaceTime.dateOf(last);
    await runGuarded(
      context,
      domain: 'money',
      message: 'France e-reporting export failed',
      action: () async {
        final report = frEReport(
          exported,
          start: DateTime(month.year, month.month),
          end: DateTime(month.year, month.month + 1, 0),
          reference: taxReference,
          dayOf: workspaceDayOf,
          matches: matches,
          instalments: books.instalments,
          basis: EReportingBasis(
            homeCountry: eReportingCountry,
            onReceipts: workspaceTaxPointBasis(
              workspace.invoiceLegal,
              workspace.countryCode,
              reference: taxReference,
            ).onReceipts,
          ),
          currency: workspace.currencyCode,
        );
        // #4163 -- a report that cannot sort a document is not written.
        if (!report.isComplete) {
          if (!context.mounted) return;
          return AppSnack.error(
            context,
            frEReportingBlockedText(l10n, report.unresolved),
            wayOut: exportWayOut(context, eReportingFixOf(report.unresolved)),
          );
        }
        await save(report.toXml(), named('e-reporting'));
      },
    );
  }
}
