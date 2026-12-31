// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The German exports of one accounting export run: the DATEV package (a
// Buchungsstapel per month and journal, the Stammdaten, the vouchers the
// rows link) and the GoBD data handover with its Verfahrensdokumentation.
// Both read the run's one snapshot; nothing here reads the period again.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';

import '../../../core/backend/schema_version.dart';
import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/jurisdiction/installed_accounting_formats.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../application/generic_journal_export.dart';
import '../application/originals_summary.dart';
import '../application/till_payments_beyond.dart';
import '../domain/accounting_export_profile.dart';
import '../domain/archive_bundle.dart';
import '../domain/audit_trail.dart';
import '../domain/gobd_package.dart';
import '../domain/seller_address.dart';
import '../providers/accounting_export_profile_providers.dart';
import '../providers/book_period_providers.dart';
import '../providers/book_profile_providers.dart' show accountingSystemsScopeProvider, tillPaymentsBeyondProvider;
import '../providers/till_second_person_providers.dart';
import 'accounting_export_journal.dart' show refuseUnreadableBooks;
import 'accounting_export_refusals.dart';
import 'accounting_export_run.dart';
import 'datev_profile.dart';
import 'e_invoice_identity.dart';
import 'export_profile_words.dart';
import 'gobd_procedure_document.dart';
import 'invoice_actions.dart';
import 'invoice_factur_x_xml.dart';
import 'invoice_original_document.dart';
import 'widgets/export_accounts_dialogs.dart';

/// #2375 — the DATEV and GoBD exports of [AccountingExportRun].
/// The number series members are numbered in.
const _memberJournal = 'member';

extension GermanAccountingExports on AccountingExportRun {
  Future<void> datevExport() async {
    // Beraternummer and Mandantennummer come from the accountant.
    // DATEV refuses an import whose numbers do not match the target
    // client, and that is a GOOD refusal: it stops a file landing in
    // the wrong company's books.
    // #4532 -- with the profiles on, the numbers the issuer keeps are offered, and kept again when asked.
    final profilesOn = featureOn(ref.read(enabledFeatureKeysProvider), accountingExportProfilesKey, byDefault: false);
    final kept = profilesOn ? await _datevProfiles() : const <DatevProfileChoice>[];
    if (!context.mounted) return;
    final datev = await showDatevAccountsDialog(
      context,
      costCentre: workspace.name,
      initial: DatevAccounts(
        reference: taxReference,
        chartCountry: accountingFormatOf(format.id).chartCountry,
      ),
      profiles: kept,
      mayKeep: profilesOn,
    );
    if (datev == null || !context.mounted) return;
    final profileId = datev.keep ? await _keepProfile(datev) : datev.profileId;
    if (!context.mounted) return;
    await runGuarded(
      context,
      domain: 'money',
      message: 'DATEV export failed',
      action: () async {
        // Unreadable periods count as open: a Stapel is never made final
        // by mistake.
        var periods = const BookPeriodsOverview();
        try {
          periods = await ref.read(bookPeriodsProvider(workspace.id).future);
        } on Exception catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'book periods unreadable for DATEV',
            error: e,
            stackTrace: st,
          );
        }
        // #3884 -- books this build cannot read in full are refused before
        // any file is built: a package without them is incomplete.
        final later = await _laterPayments();
        final held = later.stopped ?? posted;
        if (!context.mounted || refuseUnreadableBooks(context, held)) return;
        final sequences = await repo.fetchNumberSequences(workspace.id);
        final numbers = await memberNumbers();
        final package = datevPackage(
          datev: datev, periods: periods, sequences: sequences, numbers: numbers, books: held,
          laterPayments: later.postings,
        );
        if (!context.mounted) return;
        if (package.problems.isNotEmpty) {
          final fix = datevFixOf(package.problems, held);
          return AppSnack.error(
            context,
            exportRefusalText(
              context,
              l10n.datevBlocked(datevProblemsText(l10n, package.problems)),
              fix: fix,
              forMakers: datevForMakers(package.problems, held),
            ),
            wayOut: exportWayOut(context, fix, again: askAgain),
          );
        }
        // The vouchers the rows link, named by their Beleglink id.
        final filed = await _filed(package.vouchers);
        if (filed == null || !context.mounted) return;
        await _saveZip({
          for (final MapEntry(:key, :value) in package.files.entries)
            key: textBytes(value),
          for (final i in package.vouchers)
            'belege/${i.id}.pdf': filed[i.id]!.bytes,
          // #4120 — the invoices filed without their stored original, named.
          ...originalsSummaryFiles(withoutOriginal(package.vouchers, filed)),
        }, rows: package.rows, profileId: profileId);
      },
    );
  }

  /// The books of the days outside their year on which an invoice of the
  /// export was paid; nothing where no local book was read.
  Future<({List<Posting> postings, GenericJournal? stopped})> _laterPayments() async => switch (posted) {
    final JournalPosted held => ref.read(tillPaymentsBeyondProvider).read(
      workspace.id,
      year: held,
      days: paymentDaysBeyond(held.year, exported, matches),
    ),
    _ => (postings: const <Posting>[], stopped: null),
  };

  /// Builds the DATEV files from this run's held books, clock and settings.
  /// The asynchronous reads finish before this boundary; it reads no provider.
  /// [books] are the entries of the year, [laterPayments] those of the days of
  /// payment outside it.
  DatevPackage datevPackage({
    required DatevExportSettings datev,
    required BookPeriodsOverview periods,
    required List<NumberSequence> sequences,
    required Map<String, String> numbers,
    GenericJournal? books,
    List<Posting> laterPayments = const [],
  }) => buildDatevPackage(
      DatevPackageRequest(
        request: DatevRequest(
          dayOf: workspaceDayOf,
          invoices: exported,
          matches: matches,
          accounts: datevAccountsFor(bookProfiles, datev.accounts, year),
          from: DateTime(year),
          to: DateTime(year, 12, 31),
          generatedAt: now,
          consultantNumber: datev.consultantNumber,
          clientNumber: datev.clientNumber,
          accountLength: datev.accountLength,
          detail: DatevDetail(
            defaultCostCentre: datev.costCentre,
            voucherLinks: datev.voucherLinks,
          ),
          ledger: ledger,
          repartitions: repartitions,
          development: development,
          currency: workspace.currencyCode,
          batchName: workspace.name,
          taxPoints: taxPoints,
        ),
        bookProfiles: bookProfiles,
        closed: (from, to) => periods.closedOn(from)?.contains(to) ?? false,
        memberSequence: sequences.firstWhere(
          (s) => s.journal == _memberJournal,
          orElse: () => NumberSequence.defaultsFor(_memberJournal),
        ),
        debtorBase: datev.debtorBase,
        memberNumbers: numbers,
        memberNames: memberNames,
        purchases: datevPurchasesOf(books ?? posted, datev.creditorBase),
        laterPayments: laterPayments,
      ),
    );

  /// #2375 — the GoBD data handover of the year: the tables of the one
  /// snapshot, every invoice's e-invoice and PDF/A-3, the
  /// Verfahrensdokumentation with the server's schema version.
  Future<void> gobdExport() async {
    await runGuarded(
      context,
      domain: 'money',
      message: 'GoBD export failed',
      action: () async {
        // The rates and clocks of this workspace's own installation; an
        // export never states another's.
        final reference = taxReference;
        final sequences = await repo.fetchNumberSequences(workspace.id);
        int? schema;
        try {
          schema = await ref.read(schemaVersionSourceProvider).read();
        } on SchemaVersionUnavailable catch (e, st) {
          TraceLogger.instance.warn(
            'money',
            'schema version unreadable for the GoBD package',
            error: e,
            stackTrace: st,
          );
        }
        if (!context.mounted) return;
        final filed = await _filed(exported);
        if (filed == null || !context.mounted) return;
        final voucherXml = <String, String>{};
        for (final i in exported) {
          // #4120 — the CII stored with the original, where one is kept.
          voucherXml[i.id] = filed[i.id]!.xml ??
              await facturXmlOf(
                ref,
                i,
                seller: sellerOf(i, workspace),
                reference: taxReference,
                buyer: buyerOf(i, workspace),
                iban: workspaceIban(workspace),
              );
          if (!context.mounted || !stillTheSelectedSpace) return;
        }
        final vouchers = <String, Map<String, List<int>>>{
          for (final i in exported)
            i.id: {
              'belege/${i.id}.xml': textBytes(voucherXml[i.id]!),
              'belege/${i.id}.pdf': filed[i.id]!.bytes,
            },
        };
        final alone = await tillDecidedAloneIn(ref, workspace.id, year);
        final from = DateTime(year);
        final to = DateTime(year, 12, 31);
        final files = buildGobdPackage(
          GobdRequest(
            supplierName: company.name,
            currency: workspace.currencyCode, // #4938
            dayOf: workspaceDayOf,
            supplierLocation: sellerAddressOf(workspace: workspace),
            from: from,
            to: to,
            invoices: exported,
            matches: matches,
            instalments: books.instalments,
            ledger: ledger,
            repartitions: repartitions,
            purchases: books.purchases,
            memberNames: memberNames,
            sequences: sequences,
            auditEvents: buildAuditEvents(
              invoices: exported,
              matches: matches,
              timezone: workspace.timezone,
              ledger: ledger,
              acts: (exports: const [], decidedAlone: alone, memberNames: memberNames),
            ),
            taxRates: [
              for (final row in reference.where(TaxDomain.rate))
                if (row.country == country) row,
            ],
            vouchers: vouchers,
            procedure: {
              gobdProcedureFileName: textBytes(
                buildGobdProcedureDocument(l10n, (
                  workspace: workspace.name,
                  country: country,
                  reference: reference,
                  from: from,
                  to: to,
                  generatedAt: now,
                  fiscalYearStart: datevProfileFiscalStart(
                    bookProfiles,
                    from,
                    to,
                  ),
                  serverSchema: schema,
                  sequences: sequences,
                )),
              ),
            },
          ),
        );
        await _saveZip({
          ...files,
          // #4120 — the invoices filed without their stored original, named.
          ...originalsSummaryFiles(
            withoutOriginal(exported, filed, filesXml: true),
          ),
        }, rows: exported.length);
      },
    );
  }

  /// The voucher of each of [invoices], by invoice id: its stored original,
  /// made first if it is missing, else rendered now as before; null when one
  /// did not render, which ends the export: a package missing a voucher is
  /// never saved as complete.
  Future<Map<String, FiledVoucher>?> _filed(List<Invoice> invoices) async {
    final filed = <String, FiledVoucher>{};
    for (final invoice in invoices) {
      if (!context.mounted) return null;
      final voucher = await InvoiceDocumentFlow(context, ref).voucherOf(
        invoice,
        seller: sellerOf(invoice, workspace),
        buyer: buyerOf(invoice, workspace),
        iban: workspaceIban(workspace),
      );
      if (voucher.bytes.isEmpty) return null;
      filed[invoice.id] = voucher;
    }
    return filed;
  }

  /// Saves [files] as one zip and logs it with its digest.
  /// #4532 -- the active DATEV profiles of the business, each named by its issuer; none where they cannot be read (the numbers are then typed).
  Future<List<DatevProfileChoice>> _datevProfiles() async {
    try {
      final all = await ref.read(accountingExportProfilesProvider(workspace.id).future);
      final sites = ref.read(accountingSystemsScopeProvider).issuers;
      return [
        for (final p in all)
          if (!p.retired && p.formatId == datevProfileFormat)
            (id: p.id, label: p.siteId == null ? workspace.name : sites[p.siteId] ?? workspace.name, settings: p.settings),
      ];
    } on Exception catch (e, st) {
      TraceLogger.instance.warn('money', 'accounting export profiles unreadable', error: e, stackTrace: st);
      return const [];
    }
  }

  /// #4532 -- keeps the numbers of [datev] for its profile (a new one for the business as a whole when it took none); null when not kept.
  Future<String?> _keepProfile(DatevExportSettings datev) async {
    final settings = DatevProfileSettings(
      consultantNumber: datev.consultantNumber,
      clientNumber: datev.clientNumber,
      accountLength: datev.accountLength,
      debtorBase: datev.debtorBase,
      creditorBase: datev.creditorBase,
      costCentre: datev.costCentre,
      voucherLinks: datev.voucherLinks,
    );
    final commands = ref.read(accountingExportProfileCommandsProvider);
    final problem = await commands.save(workspace.id, id: datev.profileId, settings: settings);
    ref.invalidate(accountingExportProfilesProvider(workspace.id));
    if (problem != null) {
      if (context.mounted) {
        AppSnack.error(context, l10n.datevProfileNotKept(exportProfileProblemText(l10n, problem)));
      }
      return datev.profileId;
    }
    if (datev.profileId != null) return datev.profileId;
    final saved = await ref.read(accountingExportProfilesProvider(workspace.id).future);
    return saved.where((p) => !p.retired && p.siteId == null && p.formatId == datevProfileFormat).map((p) => p.id).firstOrNull;
  }

  Future<void> _saveZip(
    Map<String, List<int>> files, {
    required int rows,
    String? profileId,
  }) async {
    final bytes = zipBundle(files);
    if (!context.mounted) return;
    await savePdfToDownloads(
      context,
      ref,
      bytes: bytes,
      fileName: named(format.id),
    );
    await ref
        .read(bookPeriodCommandProvider)
        .logExportBytes(
          workspace.id,
          formatId: format.id,
          year: year,
          bytes: bytes,
          counts: (rows: rows, documents: exported.length),
          profileId: profileId,
        );
  }
}
