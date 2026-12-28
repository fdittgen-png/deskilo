// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2365 — everything one accounting export reads, read once. The books of
// the year are ONE `accounting_source_snapshot_v1` response: the ledger,
// the repartitions, the payment matches and instalments, the book profiles
// and the revisions, all of one statement. A posted format of an issuer
// keeping a local book then reads its postings once (`compute_postings`).
// No format reads anything else for the period: what the file says, it
// says about one moment.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookProfile;

import '../../../core/trace/trace_logger.dart';
import '../domain/accounting_export_formats.dart';
import '../domain/accounting_source_queries.dart';
import '../domain/accounting_source_snapshot.dart';
import '../domain/accounting_view.dart';
import '../domain/archive_bundle.dart';
import '../domain/export_year.dart';
import 'generic_journal_export.dart';
import 'journal_completeness.dart';

/// The books of one fiscal year as the accounting export holds them: ONE
/// server response for the year, cut on the workspace's own calendar, so a
/// 2026 file carries no 2024 expense and no row from a second read. The
/// payment state of each invoice is the snapshot's, settlements made
/// transparent (#831). [loaded] is the invoice list the person exports
/// from; the source must agree with it, otherwise the export stops (null)
/// instead of mixing two moments, and the caller says so to the person.
Future<ExportSourceBooks?> exportYearBooks(
  AccountingSourceQueries source,
  String workspaceId,
  int year,
  List<Invoice> invoices, {
  required List<Invoice> loaded,
}) async {
  final AccountingSourceSnapshot books;
  try {
    books =
        (await source.fetchAccountingSource(
          workspaceId: workspaceId,
          year: year,
        ))..requireInvoicesHeld([
          for (final i in loaded)
            (id: i.id, number: i.number, totalCents: i.totalCents),
        ]);
  } on AccountingSourceException catch (e, st) {
    TraceLogger.instance.warn('money', 'accounting source refused: $e\n$st');
    return null;
  }
  final view = accountingView(invoices, books.matches);
  // The invoices are the person's own list, cut here; the ledger and the
  // repartitions are already cut by the server on the workspace calendar and
  // are not cut a second time on the device's.
  final cut = exportYearScope(
    year,
    invoices: view.invoices,
    ledger: const [],
    repartitions: const [],
  );
  return (
    invoices: cut.invoices,
    matches: view.matches,
    instalments: accountingInstalments(invoices, books.matches, books.instalments),
    ledger: books.ledger,
    repartitions: books.repartitions,
    bookProfiles: books.bookProfiles,
    revisions: books.revisions,
    purchases: books.purchases,
  );
}

/// What one export run holds: the year's [books] and, for a posted format,
/// its [posted] journal (null for a format written from the documents).
/// The year archive of a local book holds [archiveYears] instead: the
/// posted journal of every fiscal year its calendar year overlaps, oldest
/// first, [posted] being the last; every other format holds none.
typedef AccountingExportInput = ({
  ExportSourceBooks books,
  GenericJournal? posted,
  List<GenericJournal> archiveYears,
});

/// #2376 — the day of the latest document the person exports, on the same
/// clock the export year is taken from: the posted formats read the fiscal
/// year that holds it.
DateTime? _latestDay(List<Invoice> invoices) {
  if (invoices.isEmpty) return null;
  final last = invoices
      .map((i) => i.issuedAt)
      .reduce((a, b) => a.isAfter(b) ? a : b);
  return DateTime(last.year, last.month, last.day);
}

class AccountingExportSource {
  const AccountingExportSource(this._source, this._journal);

  final AccountingSourceQueries _source;

  /// The posting reader, made only when a posted format asks for it.
  final GenericJournalExport Function() _journal;

  /// The journal of [year] on [profiles] without names or parties: what a
  /// posted format would be written from, or why none can be.
  Future<GenericJournal> check({
    required String workspaceId,
    required int year,
    required List<Invoice> invoices,
    required List<BookProfile> profiles,
  }) async => refusedWhenEmpty(
    await _journal().read(workspaceId, profiles, year, asOf: _latestDay(invoices)),
    invoices,
  );

  /// The books of [year] read once more, to see whether a reviewed file still describes them; no file is written from
  /// this answer. The source also holds the amounts given up, the kept credits, the refunds and the receipts, which
  /// the plain list of matches lacks. Null when the source no longer agrees with [invoices].
  Future<ExportSourceBooks?> readAgain({
    required String workspaceId,
    required int year,
    required List<Invoice> invoices,
  }) => exportYearBooks(_source, workspaceId, year, invoices, loaded: invoices);

  /// Every document of [invoices] with what was paid on it, for a report by month: the money of a month can pay a document of
  /// an earlier year, and the source answers for the documents of one year at a time. Null when it no longer agrees with
  /// [invoices].
  Future<({List<Invoice> invoices, Map<String, InvoiceMatch> matches, Map<String, List<TaxPointPayment>> instalments})?> readAllYears({
    required String workspaceId,
    required List<Invoice> invoices,
  }) async {
    final years = await Future.wait([
      for (final year in {for (final i in invoices) i.issuedAt.year})
        exportYearBooks(_source, workspaceId, year, invoices, loaded: invoices),
    ]);
    final documents = <Invoice>[];
    final matches = <String, InvoiceMatch>{};
    final instalments = <String, List<TaxPointPayment>>{};
    for (final books in years) {
      if (books == null) return null;
      // each document with what its own year says of it
      for (final i in books.invoices) {
        documents.add(i);
        if (books.matches[i.id] case final match?) matches[i.id] = match;
        if (books.instalments[i.id] case final paid?) instalments[i.id] = paid;
      }
    }
    return (invoices: documents, matches: matches, instalments: instalments);
  }

  /// The input of [formatId]'s export of [year] from [invoices] (the list
  /// the person holds) in a workspace of [country]: the one snapshot, then
  /// for a posted format the one postings read. Null when the source was
  /// refused.
  Future<AccountingExportInput?> read({
    required String formatId,
    required String workspaceId,
    required String country,
    required int year,
    required List<Invoice> invoices,
  }) async {
    final books = await exportYearBooks(
      _source,
      workspaceId,
      year,
      invoices,
      loaded: invoices,
    );
    if (books == null) return null;
    // #3334 -- what the format declares, from the registry; not a set here.
    final need = sourcesOf(formatId);
    final posted =
        need.posting == ExportPosting.only ||
        (need.posting == ExportPosting.whenLocalBook &&
            (!need.archive || archiveCarriesFec(country)) &&
            localBookOf(books.bookProfiles, year) != null);
    if (!posted) {
      return (
        books: books,
        posted: null,
        archiveYears: const <GenericJournal>[],
      );
    }
    final asOf = _latestDay(invoices);
    if (need.archive) {
      final years = await _journal().readArchiveYears(
        workspaceId,
        books.bookProfiles,
        year,
        asOf: asOf,
      );
      final checked = [for (final y in years) refusedWhenEmpty(y, invoices)];
      return (books: books, posted: checked.last, archiveYears: checked);
    }
    return (
      books: books,
      posted: refusedWhenEmpty(
        await _journal().read(
          workspaceId,
          books.bookProfiles,
          year,
          named: need.named,
          withOpening: need.withOpening,
          asOf: asOf,
        ),
        invoices,
      ),
      archiveYears: const <GenericJournal>[],
    );
  }
}
