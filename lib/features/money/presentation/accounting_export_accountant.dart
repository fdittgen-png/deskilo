// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The accountant handoff of one accounting export run (#1640): the CSV and
// its report are built first, shown, rechecked against the server, and saved
// together only on an explicit Save with nothing blocking.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/files/file_names.dart';
import '../../../core/navigation/list_detail_route.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/accountant_csv.dart';
import '../domain/accountant_handoff.dart';
import '../domain/accountant_till_lines.dart';
import '../domain/period_check_handover.dart';
import '../providers/book_period_providers.dart';
import '../providers/book_profile_providers.dart' show accountingExportSourceProvider;
import '../providers/money_workspace_seam.dart';
import '../providers/period_check_providers.dart';
import '../providers/till_sales_left_out_providers.dart';
import 'accounting_export_run.dart';
import 'accounting_export_till_sales.dart';
import 'invoice_actions.dart';
import 'invoice_documents.dart' show businessDocumentLocale;
import 'letter_words.dart' show l10nForLanguage;
import 'widgets/accountant_handoff_preflight.dart';
import 'widgets/handoff_period_check.dart';
import 'widgets/till_sales_left_out_section.dart';

extension AccountantAccountingExports on AccountingExportRun {
  /// The till of the export's year by day; null where it cannot be read, or where nobody tells it.
  Future<TillVatDays?> _tillOfYear() async {
    try {
      return await ref.read(tillVatDaysReaderProvider)?.read((workspaceId: workspace.id, from: DateTime(year), to: DateTime(year, 12, 31)));
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the till could not be read for the list of the accountant', error: e, stackTrace: st);
      return null;
    }
  }

  /// The lines of the list for what the till [sold], in the [words] of the business.
  List<AccountantTillLine> _tillLines(TillVatDays sold, AppLocalizations words) => accountantTillLines(
    sold,
    zeroCategory: vatRegimeFromWire(workspace.vatRegime).taxCategoryCode,
    tillName: (name) => name.isEmpty ? words.tillTitle : words.vatReportTill(name),
    titleOf: (d) => d.isCorrection ? '${words.acctKindTillCorrection} ${d.reverses}' : words.acctKindTillDay,
  );

  /// Whether the till still says the [reviewed] lines; the person is told where it does not, or no longer answers.
  Future<bool> _stillTheReviewedTill(List<AccountantTillLine> reviewed, AppLocalizations words) async {
    final sold = await _tillOfYear();
    if (!context.mounted) return false;
    if (sold != null && _tillLines(sold, words).join('\n') == reviewed.join('\n')) return true;
    AppSnack.error(context, l10n.handoffChanged);
    return false;
  }

  /// Hands the year's documents over: the file is built and shown, a business
  /// that keeps a book is asked whether the year adds up, and only then is
  /// the folder saved, with the result of that check in it.
  Future<void> accountantCsvExport() async {
    final check = _periodCheck();
    await runGuarded(
      context,
      domain: 'money',
      message: 'accountant CSV export failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        final business = businessDocumentLocale(ref);
        final words = await l10nForLanguage(business.language);
        final sold = await _tillOfYear();
        if (!context.mounted) return;
        // a list without a document and without the till would be a header that looks finished
        if (sold == null && exported.isEmpty) {
          return AppSnack.error(
            context,
            l10n.exportTillUnread,
            action: SnackBarAction(key: const ValueKey('export-till-retry'), label: l10n.commonRetry, onPressed: askAgain),
          );
        }
        final till = sold == null ? const <AccountantTillLine>[] : _tillLines(sold, words);
        final leftOut = sold == null ? null : accountantTillLeftOut(sold);
        final csv = buildAccountantCsv(
          invoices: exported,
          matches: matches,
          generatedAt: now,
          workspaceName: workspace.name,
          till: till,
        );
        final report = buildAccountantHandoff(
          invoices: exported,
          matches: matches,
          csv: csv,
          generatedAt: now,
        ).withTill(till).quoting(await handoffTransfers());
        if (!context.mounted) return;
        if (!await showAccountantHandoffPreflight(
          context,
          report,
          check: check,
          tillSales: TillSalesLeftOutSection(
            documents: true,
            counted: leftOut,
            period: (workspaceId: workspace.id, from: DateTime(year), to: DateTime(year, 12, 31), issuerSiteId: null),
          ),
        )) {
          return;
        }
        if (!await _stillTheReviewedBooks()) return;
        if (sold != null && !await _stillTheReviewedTill(till, words)) return;
        final note = leftOut != null
            ? tillSalesNoteOf(leftOut, words, year: year, formatLocale: business.language)
            : await tillSalesNote(
                // the till was not read for the list, so the list holds none of its sales
                ref.read(tillSalesNotInDocumentsReaderProvider),
                words,
                workspaceId: workspace.id,
                year: year,
                formatLocale: business.language,
              );
        // The CSV and its report travel together, with what the till sold beside them.
        final stem = safeFileSlug('accounting ${workspace.name} $label');
        final bytes = accountantHandoffArchive(
          csv: csv,
          csvName: '$stem.csv',
          report: report,
          beside: {if (check != null) periodCheckFileName: check.file, tillSalesFileName: ?note},
        );
        if (!context.mounted) return;
        final handedOut = await savePdfToDownloads(
          context,
          ref,
          bytes: bytes,
          fileName: '$stem.zip',
        );
        // Recorded like every other file that leaves the books, so the next
        // check knows that these documents went out.
        if (!handedOut) return;
        await ref
            .read(bookPeriodCommandProvider)
            .logExportBytes(
              workspace.id,
              formatId: format.id,
              year: year,
              bytes: bytes,
              counts: (rows: report.csvRows, documents: exported.length),
            );
      },
    );
    check?.dispose();
  }

  /// The check of the export year for the default site; null where the
  /// business keeps no book, and the hand-over then asks for none.
  HandoffPeriodCheck? _periodCheck() {
    if (!featureOn(
      ref.read(enabledFeatureKeysProvider),
      accountingBookKey,
      byDefault: false,
    )) {
      return null;
    }
    return HandoffPeriodCheck(
      read: () async {
        final sites = await ref.read(sitesProvider.future);
        final site =
            sites.where((s) => s.isDefault).firstOrNull ?? sites.first;
        final check = await ref
            .read(periodCheckReaderProvider)
            .read(workspace.id, site.id, DateTime(year), DateTime(year, 12, 31));
        return (check: check, siteName: sites.length > 1 ? site.name : null);
      },
      onOpen: (path) {
        Navigator.of(context, rootNavigator: true).pop(false);
        openRecordOver(context, path);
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
    // taken before the first wait: the screen may be gone after it
    final source = ref.read(accountingExportSourceProvider);
    final now = [
      for (final i in await invoiceQueries.fetchInvoices(workspace.id))
        if (ids.contains(i.id)) i,
    ];
    // Read the way the export was, else what one reading leaves out would look like a change. A source that refuses no
    // longer holds the reviewed invoices.
    final fresh = await source.readAgain(workspaceId: workspace.id, year: year, invoices: now);
    if (!context.mounted) return false;
    final kept = {for (final i in exported) i.id};
    if (fresh == null ||
        !stillTheSelectedSpace ||
        accountantScopeDigest(fresh.invoices, fresh.matches, kept) !=
            accountantScopeDigest(exported, matches, kept)) {
      AppSnack.error(context, l10n.handoffChanged);
      return false;
    }
    return true;
  }
}
