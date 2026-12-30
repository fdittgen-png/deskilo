// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One accounting export, once its books are read: each format is a
// method here, so the screen's entry point only gathers and asks.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/files/file_names.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/generic_journal_export.dart' show localBookOf;
import '../domain/accounting_connection.dart';
import '../domain/accounting_journals.dart';
import '../domain/accounting_targets_saft.dart';
import '../domain/document_numbering.dart';
import '../domain/export_year.dart';
import '../domain/invoice_queries.dart';
import '../domain/report_data.dart';
import '../domain/seller_address.dart';
import '../domain/vat_account.dart';
import '../providers/accounting_connection_providers.dart';
import '../providers/book_period_providers.dart';
import '../providers/book_profile_providers.dart';
import '../providers/money_providers.dart';
import '../providers/money_workspace_seam.dart' show Workspace;
import '../providers/till_sales_left_out_providers.dart';
import '../providers/vat_declaration_providers.dart';
import 'accounting_export.dart';
import 'accounting_export_accountant.dart';
import 'accounting_export_archive.dart';
import 'accounting_export_bc.dart';
import 'accounting_export_context.dart';
import 'accounting_export_e_reporting.dart';
import 'accounting_export_fec.dart';
import 'accounting_export_german.dart';
import 'accounting_export_journal.dart';
import 'accounting_export_refusals.dart';
import 'accounting_export_saft.dart';
import 'accounting_export_saft_audit.dart';
import 'accounting_export_sage.dart';
import 'accounting_export_sage50_ca.dart';
import 'accounting_export_swiss.dart';
import 'accounting_export_till_sales.dart';
import 'accounting_export_xero.dart';
import 'e_invoice_identity.dart';
import 'export_without_invoices.dart';
import 'export_year_books.dart';
import 'invoice_actions.dart';
import 'invoice_documents.dart';
import 'report_strings_l10n.dart';
import 'vat_report_actions.dart';
import 'widgets/accounting_export_sheet.dart';

/// THE ACCOUNTING EXPORT, one run: [start] gathers the books and asks
/// which format, then the format's own method writes the file.
class AccountingExportRun {
  AccountingExportRun(
    this.context,
    this.ref,
    this.invoices, {
    required this.label,
    this.asked,
    this.reportMonth,
    this.window,
  }) : l10n = context.l10n,
       association = ref.read(sellerIsAssociationProvider),
       _business = ref.read(currentWorkspaceProvider).value;

  final BuildContext context;
  final WidgetRef ref;
  final List<Invoice> invoices;
  final String label;

  /// The format chosen before the run; null asks with the sheet.
  final AccountingFormat? asked;

  /// The days the page narrowed [invoices] to, which the till is asked for as well; null is everything.
  final ExportWindow? window;

  /// How far the till reaches in [window].
  late final TillReach till;

  /// The month chosen for the French sales report; none is the latest that has something to report.
  DateTime? reportMonth;
  final AppLocalizations l10n;
  late final ReportStrings words; // the business's language, waited for by [start]
  final bool association;

  /// The business of [invoices], as it was when the run was made: before any wait.
  final Workspace? _business;
  Workspace get workspace => _business!;
  late final AccountingFormat format;

  /// The workspace's own tax reference, read once at the start of the run.
  late final TaxReferenceSet taxReference;
  late final DateTime Function(DateTime) workspaceDayOf; // with taxReference
  late final int year;
  late final Map<String, InvoiceMatch> matches;
  late final InvoiceParty company;
  late final String country;
  late final DateTime now;
  late final bool development;
  late final ExportSourceBooks books;

  /// The posted journal of a posted format, read with [books] (#2365).
  late final GenericJournal? posted;
  late final List<GenericJournal> archiveYears; // the archive's, one per fiscal year
  late final List<VatTaxPointAmount> taxPoints;
  late final Map<String, String> memberNames;

  List<Invoice> get exported => books.invoices;
  List<LedgerEntry> get ledger => books.ledger;
  List<ExpenseRepartition> get repartitions => books.repartitions;
  List<BookProfile> get bookProfiles => books.bookProfiles;
  /// The member numbers held today, by member id: a document issued
  /// before numbers were frozen carries none. Awaited, never the list of
  /// whatever moment the provider was last read in.
  Future<Map<String, String>> memberNumbers() async => {
    for (final m in (await ref.read(workspaceMembersProvider.future)).withJoined)
      m.id: m.memberNumber,
  };
  /// #2378 — the archive's first file: the VAT account of the returns whose
  /// period ends in [year] (reg. 32), when the space prepared any.
  Future<Map<String, List<int>>> vatAccountFiles() async =>
      archiveVatAccount(await ref.read(vatDeclarationsProvider.future), year);
  /// #2378 — the Transfers list of the export year, which the handoff
  /// report quotes; null while the accounting systems are off, since the
  /// space then keeps no such list.
  Future<AccountingTransfers?> handoffTransfers() async =>
      featureOn(ref.read(enabledFeatureKeysProvider), accountingConnectorsKey,
              byDefault: false)
          ? ref.read(accountingConnectionCommandProvider).yearTransfers(workspace.id, year)
          : null;
  InvoiceQueries get invoiceQueries => ref.read(invoiceQueriesProvider);
  DocumentNumbering get repo => ref.read(documentNumberingProvider);

  static void refreshSources(WidgetRef ref) => memberNameReads.forEach(ref.invalidate); // what Retry asks again

  /// True while the space this run exports is still the selected one.
  bool get stillTheSelectedSpace => ref.read(currentWorkspaceProvider).value?.id == workspace.id;

  /// Asks this export's own questions again after an answer was refused, on
  /// the books as they are then; only in the space the run began in, since its
  /// documents are that space's.
  void askAgain() {
    if (!context.mounted) return;
    if (!stillTheSelectedSpace) return AppSnack.error(context, l10n.refusalChangedMeanwhile);
    _again(format);
  }

  /// The same export once more, for [chosen] or with the sheet.
  void _again(AccountingFormat? chosen) =>
      unawaited(exportAccountingFile(context, ref, invoices, label: label, format: chosen,
          days: (window: window, reportMonth: reportMonth)));

  /// Gathers the books, asks which format and for its details, and
  /// exports.
  Future<void> start() async {
  if (_business == null) return;
  till = await readTillReach(ref.read(tillVatDaysReaderProvider), (workspaceId: workspace.id, window: window));
  if (!context.mounted || !stillTheSelectedSpace) return;
  final newest = exportYearOf(invoices, till.lastSale, window: window);
  if (newest == null) return _sayNothingToExport();
  year = newest;
  // #3850 no amount or date
  words = reportStringsOf(await l10nForLanguage(businessDocumentLocale(ref).language), formatLocale: null);
  // The books of one business are never written with another one's names and rules.
  if (!context.mounted || !stillTheSelectedSpace) return;
  company = switch (invoices.lastOrNull) {
    final last? => sellerOf(last, workspace),
    null => workspaceParty(workspace),
  };
  country = workspace.countryCode.toUpperCase();
  // Read once, before the sheet: every format and step states this reference.
  if (refusedForMissingReference()) return;
  final formats = exportFormatsOf(ref, country, reference: taxReference);
  final said = asked == null ? await _said(formats) : (refusals: const <String, FormatRefusal>{}, notes: const <String, String>{});
  if (!context.mounted) return;
  // The page may be built again under the open sheet, so a way out of it goes through the router.
  final router = GoRouter.maybeOf(context);
  final chosen = asked ?? await showAccountingExportSheet(
    context,
    formats: formats,
    refusals: said.refusals,
    tillSales: ExportSheetTill(
      notes: said.notes,
      files: _tillOfSheet(formats),
      salesReport: SalesReportMonth(
        workspaceId: workspace.id, invoices: invoices, lastTillSale: till.lastSale, onMonth: (month) => reportMonth = month),
    ),
    onFix: (fix) => unawaited(router?.push(fix.route!)),
    notices: [if (registeredSystemsFor(country, reference: taxReference) case final s when s.isNotEmpty) l10n.exportDenmarkRegisteredSystem(s.join(', ')),
        ...importNotices(l10n, country, reference: taxReference)],
  );
  if (chosen == null || !context.mounted) return;
  format = chosen;

  // Refused BEFORE anything is built. A file the authority rejects on
  // its name alone wastes the owner's time in the worst possible place:
  // after they have sent it.
  if (format.needsLegalId &&
      company.legalId.replaceAll(RegExp('[^0-9]'), '').isEmpty) {
    AppSnack.error(
      context,
      l10n.fecMissingSiren,
      wayOut: exportWayOut(context, ExportFix.legalIdentity),
    );
    return;
  }

  now = ref.read(clockProvider).now();
  // #936 — the purchases side travels with the sales side, and a
  // development workspace's books are marked as such.
  development = !workspace.env.isProduction;
  // #2365 — the books of the export year only, read once: the one source
  // response (#831: settlements transparent in its matches), and for a
  // posted format its postings. Nothing below reads the period again.
  final read = await exportInputOrSay(context, () => ref.read(accountingExportSourceProvider).read(
      formatId: format.id, workspaceId: workspace.id, country: country, year: year, invoices: invoices, lastTillSale: till.lastSale));
  if (read == null || !context.mounted) return;
  books = read.books;
  posted = read.posted; archiveYears = read.archiveYears;
  matches = books.matches;
  // #2355 — when each invoice's VAT falls due, on the basis the
  // declaration uses: the FEC's collected VAT and DATEV's tax periods
  // then agree with the return and the VAT report.
  taxPoints = vatTaxPointParts(
    exported,
    matches: matches,
    instalments: books.instalments,
    basis: workspaceTaxPointBasis(
      workspace.invoiceLegal,
      workspace.countryCode,
      reference: taxReference,
    ),
    reference: taxReference, dayOf: workspaceDayOf,
  );
  // #3680 — an export waits for every name; a failed read fails the run.
  memberNames = await ref.read(memberNamesAsSentProvider);
  if (!context.mounted || !stillTheSelectedSpace) return;
  noteDevelopmentBooks(context, development: development);
  await _perform();
}

  /// Neither an invoice nor a sale at the till: nothing to export, or, where the till could not be read, that nobody knows, with a
  /// way to try again.
  void _sayNothingToExport() {
    if (till.unread == null) return AppSnack.info(context, l10n.invoiceAccountingExportEmpty);
    AppSnack.error(
      context,
      l10n.exportTillUnread,
      action: SnackBarAction(key: const ValueKey('export-till-retry'), label: l10n.commonRetry, onPressed: () => _again(asked)),
    );
  }

  /// What the sheet says of the till above [formats]: the sales they leave out, and first that its years could not be read, if so.
  Widget _tillOfSheet(List<AccountingFormat> formats) => Builder(
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (till.unread case final error?)
          ExportTillUnread(
            error: error,
            year: year,
            onRetry: () {
              Navigator.of(sheet).pop();
              _again(null);
            },
          ),
        ExportTillSales(workspaceId: workspace.id, year: year, invoices: invoices, formats: formats, lastTillSale: till.lastSale),
      ],
    ),
  );

  /// What the rows of [formats] say: which the books stop, and which would hold no sale because the year has no invoice.
  Future<({Map<String, FormatRefusal> refusals, Map<String, String> notes})> _said(List<AccountingFormat> formats) async {
    final books = await _refusals(formats);
    return saidWithoutInvoices(l10n, formats, books.refusals, invoices: invoices, year: year, hasLocalBook: books.hasLocalBook);
  }

  /// Which of [formats] the books stop, and why, and whether there is a book. A read that fails refuses
  /// nothing here: the export reads the books again and says its failure.
  Future<({Map<String, FormatRefusal> refusals, bool hasLocalBook})> _refusals(List<AccountingFormat> formats) async {
    const none = (refusals: <String, FormatRefusal>{}, hasLocalBook: false);
    if (!featureOn(ref.read(enabledFeatureKeysProvider), accountingBookKey, byDefault: false)) return none;
    try {
      final profiles = await ref.read(bookProfilesProvider.future);
      final journal = await ref.read(accountingExportSourceProvider)
          .check(workspaceId: workspace.id, year: year, invoices: invoices, profiles: profiles, lastTillSale: till.lastSale);
      if (!context.mounted) return none;
      final hasLocalBook = localBookOf(profiles, year) != null;
      return (hasLocalBook: hasLocalBook, refusals: formatRefusals(formats, journalRefusalOf(context, journal),
          country: country, hasLocalBook: hasLocalBook,
          opens: (fix) => openExportFix(context, fix)));
    } on Exception catch (e, st) {
      TraceLogger.instance.warn('money', 'export check failed', error: e, stackTrace: st);
      return none;
    }
  }

  Future<void> _perform() async {
    // #3334 -- the writer family the format declares, not its id.
    switch (format.kind) {
      case ExportKind.fec:
        await fecExport();
      case ExportKind.datev: await datevExport();
      case ExportKind.sage: await sageExport();
      case ExportKind.xeroInvoices: await xeroInvoiceFileExport();
      case ExportKind.swissKmu:
        await swissJournalExport(SwissJournalLayout.kmu, stem: 'mwst buchungen');
      case ExportKind.swissBanana:
        await swissJournalExport(SwissJournalLayout.banana, stem: 'banana');
      case ExportKind.saftPortugal: await safTExport(portugal: true);
      case ExportKind.saft: await safTExport(portugal: false);
      case ExportKind.accountantCsv:
        await accountantCsvExport();
      case ExportKind.archiveBundle:
        await archiveBundleExport();
      case ExportKind.gobd:
        await gobdExport();
      case ExportKind.frEReporting:
        await frEReportingExport();
      case ExportKind.auditTrail:
        await auditTrailExport();
      case ExportKind.bookReport:
        await fecActions.bookReport(format.id, posted, letterhead: {'workspace': workspace.name,
            'workspace_address': sellerAddressOf(workspace: workspace), 'currency': workspace.currencyCode, ...legalMentionData(words, workspace, reference: taxReference)});
      case ExportKind.saftFinancial:
        await safTFinancialExport();
      case ExportKind.genericJournal:
        await exportGenericJournal(context, () async => journalFileOf(posted!, journals: journals), save: saveJournal);
      case ExportKind.bcJournal: await bcJournalExport(stem: 'business central');
      case ExportKind.sage50CaJournal: await sage50CaJournalExport(stem: 'sage 50 journal');
    }
  }

  /// Saves and logs [content]; answers the log row's id, null when nothing
  /// was logged.
  Future<String?> save(String content, String fileName, [FiscalYear? period]) async {
    final bytes = Uint8List.fromList(utf8.encode(content));
    if (!context.mounted) return null;
    await savePdfToDownloads(context, ref, bytes: bytes, fileName: fileName);
    return ref.read(bookPeriodCommandProvider).logExport(workspace.id, formatId: format.id,
        year: year, content: content, documents: exported.length, period: period);
  }

  FecExportActions get fecActions =>
      FecExportActions(context, ref, (workspaceId: workspace.id, currency: workspace.currencyCode, legalId: company.legalId, development: development, journals: journals));
  FecJournals get journals => accountingJournalsOf(workspace.accountingJournals); // #3470: one read for every file

  String named(String stem) => '${safeFileSlug('$stem ${workspace.name} $label')}.${format.extension}';
}
