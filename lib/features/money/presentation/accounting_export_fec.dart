// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The FEC of an accounting export run, the year archive's FEC and the
// books printed from the postings. The FEC is cut on the fiscal year of
// the book profile and named after its closing day; a year whose periods
// are not all closed is provisional, which the person is told and the
// archive's manifest states, never the file itself.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../application/generic_journal_export.dart';
import '../domain/accounting_format.dart';
import '../domain/accounting_journals.dart';
import '../domain/archive_bundle.dart';
import '../domain/invoice_line_text.dart';
import '../providers/book_period_providers.dart';
import 'accounting_export_journal.dart';
import 'accounting_export_run.dart';
import 'book_report_actions.dart';
import 'vat_tax_point_labels.dart';
import 'widgets/export_accounts_dialogs.dart';

/// Who the FEC is for: the space, the currency it books in (the FEC is
/// written in euros only), the issuer's legal id, and whether the space's
/// books are a development copy.
typedef FecExportScope = ({
  String workspaceId,
  String currency,
  String legalId,
  bool development,
  FecJournals journals,
});

/// The formats of [country] the space may choose: the books printed from
/// the postings, and #2379 the SAF-T Financial files written from them,
/// only where the space keeps a book.
List<AccountingFormat> exportFormatsOf(
  WidgetRef ref,
  String country, {
  required TaxReferenceSet reference,
}) {
  final book = featureOn(
    ref.read(enabledFeatureKeysProvider),
    accountingBookKey,
    byDefault: false,
  );
  return [
    for (final f in formatsFor(country, reference: reference))
      if (book ||
          !(bookReportFormats.contains(f.id) ||
              safTFinancialFormats.contains(f.id)))
        f,
  ];
}

/// The FEC and the books of one export run, for [scope]: the posted FEC
/// saved for its fiscal year, the year archive's FEC, the book reports.
class FecExportActions {
  const FecExportActions(this.context, this.ref, this.scope);

  final BuildContext context;
  final WidgetRef ref;
  final FecExportScope scope;

  /// The periods and the export log, or none when they cannot be read: the
  /// year then counts as open, which never makes a FEC final by mistake.
  Future<BookPeriodsOverview> _periods() async {
    try {
      return await ref.read(bookPeriodsProvider(scope.workspaceId).future);
    } on Exception catch (e, st) {
      TraceLogger.instance.warn('money', 'book periods unreadable: $e\n$st');
      return const BookPeriodsOverview();
    }
  }

  /// The FEC of the postings [posted]: refused with its reason, or saved
  /// through [save] under `<SIREN>FEC<closing>.txt` for its fiscal year;
  /// the person is told when that year is still open.
  Future<void> exportPosted(
    GenericJournal posted, {
    required Future<void> Function(
      String content,
      String fileName,
      FiscalYear year,
    )
    save,
  }) async {
    final year = posted is JournalPosted ? posted.year : null;
    await exportGenericJournal(
      context,
      () async => postedFecFileOf(posted, journals: scope.journals),
      save: (content) async {
        final period = year!;
        await save(
          content,
          fecFileName(scope.legalId, period.to, development: scope.development),
          period,
        );
        final periods = await _periods();
        if (!context.mounted || fiscalYearClosed(periods, period)) return;
        AppSnack.info(context, context.l10n.fecProvisional);
      },
    );
  }

  /// Whether the space's currency is the one the FEC is written in; when
  /// it is not, the person is told which currency the space books in.
  bool currencyAllowed() {
    if (isEuroFormatCurrency(scope.currency)) return true;
    AppSnack.error(context, context.l10n.fecCurrencyRefused(scope.currency));
    return false;
  }

  /// The year's FEC and its period: the posted one when [posted] holds the
  /// postings, else the one [documents] writes for the calendar [year];
  /// null when the posted one was refused (the person was told why).
  Future<({String fec, FiscalYear period, Set<String> thirdParties})?> _yearFec(
    GenericJournal? posted,
    int year,
    YearDocumentFec documents,
  ) async {
    if (posted case final JournalPosted books) {
      final written = postedFecOf(books, journals: scope.journals);
      if (written is JournalFile) {
        return (
          fec: written.content,
          period: books.year,
          thirdParties: thirdPartyAccountsOf(books),
        );
      }
      await exportGenericJournal(
        context,
        () async => written,
        save: (_) async {},
      );
      return null;
    }
    if (!currencyAllowed()) return null;
    return (
      fec: documents.fec(),
      period: FiscalYear.calendar(year),
      thirdParties: documents.thirdParties,
    );
  }

  /// Whether a fiscal year of the archive's [years] has books the engine
  /// could not post: the person is told which roles or rates are missing,
  /// and no archive is made.
  bool archiveYearBlocked(List<GenericJournal> years) {
    final l10n = context.l10n;
    for (final journal in years) {
      final said = switch (journal) {
        JournalBlocked(:final roles) => l10n.journalBlocked(roles.join(', ')),
        JournalUnreadable(:final count) => l10n.journalUnreadableEntries(count),
        JournalNeedsRates(:final documents) => l10n.journalNeedsRates(
          documents.join(', '),
        ),
        _ => null,
      };
      if (said != null) {
        AppSnack.error(context, said);
        return true;
      }
    }
    return false;
  }

  /// Adds the FEC of each fiscal year of [years] (the archive's posted
  /// journals, oldest first; none when the space keeps no book, and the
  /// documents then write the calendar [year]'s) to the archive [files] of
  /// a space in [country] (only France's archive carries one). A closed
  /// year's FEC is final, logged once, and must match what was logged;
  /// false when the archive must not be made (the person was told why),
  /// and then nothing is logged.
  Future<bool> addYearFec(
    Map<String, List<int>> files, {
    required String country,
    required List<GenericJournal> years,
    required int year,
    required YearDocumentFec documents,
  }) async {
    if (!archiveCarriesFec(country)) return true;
    final periods = await _periods();
    final writes = <ArchiveFecWrite>[];
    final finals = <({String fec, FiscalYear period})>[];
    for (final posted in years.isEmpty ? const <GenericJournal?>[null] : years) {
      final source = await _yearFec(posted, year, documents);
      if (source == null) return false;
      final (:fec, :period, :thirdParties) = source;
      final plan = archiveFecPlan(
        fec: fec,
        fileName: fecFileName(
          scope.legalId,
          period.to,
          development: scope.development,
        ),
        year: period,
        closed: fiscalYearClosed(periods, period),
        exports: periods.exports,
        contract: checkFecImportContract(
          textBytes(fec),
          year: period,
          thirdPartyAccounts: thirdParties,
        ),
      );
      if (!context.mounted) return false;
      switch (plan) {
        case ArchiveFecChanged(:final logged):
          AppSnack.error(
            context,
            context.l10n.fecArchiveChanged(appFormatOf(context).date(logged.exportedAt)),
          );
          return false;
        case final ArchiveFecWrite write:
          writes.add(write);
          if (write.logNow) finals.add((fec: fec, period: period));
      }
    }
    addArchiveFec(files, country, archiveFecMembers(writes));
    for (final (:fec, :period) in finals) {
      await ref
          .read(bookPeriodCommandProvider)
          .logExport(
            scope.workspaceId,
            formatId: archiveFecFormatId,
            year: year,
            content: fec,
            documents: 0,
            period: period,
          );
    }
    return true;
  }

  /// The book report [kindId] of the postings [posted], headed by
  /// [letterhead] (the space's name, address and legal mentions), or why
  /// there is none.
  Future<void> bookReport(
    String kindId,
    GenericJournal? posted, {
    required Map<String, Object?> letterhead,
  }) async {
    if (posted case final JournalPosted books) {
      return BookReportPrint(
        context,
        ref,
      ).show(
        kindId: kindId,
        books: books,
        letterhead: letterhead,
        journals: scope.journals,
      );
    }
    await exportGenericJournal(
      context,
      () async => posted ?? const JournalNeedsLocalBook(),
      save: (_) async {},
    );
  }
}

/// The FEC an archive writes from the documents when no book is kept, and
/// the accounts its third-party lines are booked on.
typedef YearDocumentFec = ({String Function() fec, Set<String> thirdParties});

/// The document FEC export of one captured accounting run.
extension FrenchAccountingExports on AccountingExportRun {
  /// Writes the document FEC from this run's captured books and context.
  String documentFec(FecAccounts accounts) => buildFecFile(FecRequest(
      dayOf: workspaceDayOf,
      reference: taxReference,
      currency: workspace.currencyCode,
      invoices: exported,
      matches: matches,
      company: company,
      accounts: accounts.withJournals(journals),
      lineText: invoiceLineTextOfBooks(words, exported,
          liveAssociation: association),
      customersLabel: l10n.fecAccountCustomers,
      revenueLabel: l10n.fecAccountRevenue,
      bankLabel: l10n.bookRoleBank,
      vatLabel: l10n.fecAccountVat,
      ledger: ledger,
      memberNames: memberNames,
      repartitions: repartitions,
      expensesLabel: l10n.fecAccountExpenses,
      taxPoints: taxPoints,
      vatPendingLabel: vatWords(l10n).fecAccountVatPending,
    ));

  /// The FEC export of the run: a local book's postings on its own chart
  /// (#2365), or the documents on the accounts the owner confirms — their
  /// own VAT account (0072) if they set one; the dialog is where it can
  /// still be corrected.
  Future<void> fecExport() async {
    if (posted case final journal?) return fecActions.exportPosted(journal, save: save);
    if (!fecActions.currencyAllowed()) return;
    final accounts = await showFecAccountsDialog(
      context,
      initial: fecAccountsOf(reference: taxReference, journals: journals,
          vat: workspace.vatAccount.isEmpty ? null : workspace.vatAccount),
    );
    if (accounts == null || !context.mounted) return;
    await runGuarded(
      context,
      domain: 'money',
      message: 'FEC export failed',
      errorText: l10n.workspaceGenericError,
      action: () => save(
        documentFec(accounts),
        fecFileName(company.legalId, DateTime(year, 12, 31),
            development: development),
      ),
    );
  }
}
