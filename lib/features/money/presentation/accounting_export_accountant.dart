// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The accountant handoff of one accounting export run (#1640): the CSV and
// its report are built first, shown, rechecked against the server, and saved
// together only on an explicit Save with nothing blocking.
import '../../../core/files/file_names.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../domain/accountant_csv.dart';
import '../domain/accountant_handoff.dart';
import '../domain/accounting_view.dart';
import 'accounting_export_run.dart';
import 'invoice_actions.dart';
import 'widgets/accountant_handoff_preflight.dart';

extension AccountantAccountingExports on AccountingExportRun {
  Future<void> accountantCsvExport() async {
    await runGuarded(
      context,
      domain: 'money',
      message: 'accountant CSV export failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        final csv = buildAccountantCsv(
          invoices: exported,
          matches: matches,
          generatedAt: now,
          workspaceName: workspace.name,
        );
        final report = buildAccountantHandoff(
          invoices: exported,
          matches: matches,
          csv: csv,
          generatedAt: now,
        ).quoting(await handoffTransfers());
        if (!context.mounted) return;
        if (!await showAccountantHandoffPreflight(context, report)) return;
        if (!await _stillTheReviewedBooks()) return;
        // The CSV and its report travel together.
        final stem = safeFileSlug('accounting ${workspace.name} $label');
        final bytes = accountantHandoffArchive(
          csv: csv,
          csvName: '$stem.csv',
          report: report,
        );
        if (!context.mounted) return;
        await savePdfToDownloads(
          context,
          ref,
          bytes: bytes,
          fileName: '$stem.zip',
        );
      },
    );
  }

  /// #1640 — a bounded recheck: the same documents read again from the
  /// server must give the same fingerprint, in the same space, or the
  /// reviewed file no longer describes the books. #2365 — both sides cut to
  /// the file's documents: the export's matches are its source's, not every
  /// year's.
  Future<bool> _stillTheReviewedBooks() async {
    final ids = {for (final i in invoices) i.id};
    final fresh = accountingView([
      for (final i in await invoiceQueries.fetchInvoices(workspace.id))
        if (ids.contains(i.id)) i,
    ], await invoiceQueries.fetchInvoiceMatches(workspace.id));
    if (!context.mounted) return false;
    final kept = {for (final i in exported) i.id};
    if (!stillTheSelectedSpace ||
        accountantScopeDigest(fresh.invoices, fresh.matches, kept) !=
            accountantScopeDigest(exported, matches, kept)) {
      AppSnack.error(context, l10n.handoffChanged);
      return false;
    }
    return true;
  }
}
