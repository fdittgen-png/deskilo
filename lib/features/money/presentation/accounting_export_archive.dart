// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fiscal year's archive of one accounting export run (#957) and its audit
// trail: every invoice as PDF/A-3 with its embedded e-invoice, the register
// with each document's integrity word, the FEC, the audit trail and the files
// already handed out for the year (#2377).

import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../../../core/trace/guarded.dart';
import '../application/originals_summary.dart';
import '../domain/accounting_journals.dart';
import '../domain/archive_bundle.dart';
import '../domain/audit_trail.dart';
import '../domain/invoice_line_text.dart';
import '../providers/book_period_providers.dart';
import '../providers/till_second_person_providers.dart';
import 'accounting_export_handover.dart';
import 'accounting_export_run.dart';
import 'accounting_export_swiss.dart';
import 'bank_reconciliation_archive.dart';
import 'document_policies.dart';
import 'e_invoice_identity.dart';
import 'invoice_actions.dart';
import 'invoice_original_document.dart';

extension ArchiveAccountingExports on AccountingExportRun {
  /// Writes the archive of the export year. What its documents are printed
  /// with, the business's own template among it, is read first and awaited: a
  /// read that fails is thrown to the export, which says so and offers to try
  /// again, and nothing is written.
  Future<void> archiveBundleExport() async {
    await readDocumentPolicies(ref);
    if (!context.mounted) return;
    await runGuarded(
      context,
      domain: 'money',
      message: 'archive bundle failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        // #2365 — a local book's archive carries its posted FEC, the one
        // the FEC export writes; a role left unmapped stops the archive.
        if (fecActions.archiveYearBlocked(archiveYears)) return;
        final files = await _archiveFiles();
        if (files == null || !context.mounted) return;
        // #2377 — the manifest names every member's digest; the archive's
        // own digest is logged with who downloaded it and when.
        final bytes = zipBundle(
          withManifest(withRetentionNotice(files, country, year)),
        );
        final handedOut = await savePdfToDownloads(
          context,
          ref,
          bytes: bytes,
          fileName: archiveBundleFileName(
            company.legalId,
            year,
            development: development,
          ),
        );
        // A download that did not happen is no access to the books.
        if (!handedOut) return;
        await ref
            .read(bookPeriodCommandProvider)
            .logExportBytes(
              workspace.id,
              formatId: format.id,
              year: year,
              bytes: bytes,
              counts: (rows: files.length, documents: exported.length),
            );
      },
    );
  }

  /// Every file of the archive, or null when one could not be made: an
  /// archive missing a document is never saved as complete.
  Future<Map<String, List<int>>?> _archiveFiles() async {
    final yearInvoices = exported;
    // #1154 — the signature checks are independent server calls: all of
    // them in flight at once, not one round-trip per invoice. PDF
    // generation stays sequential to limit memory.
    final verdicts = await Future.wait<String>(
      yearInvoices.map((i) => repo.verifyInvoiceSignature(i.id)),
    );
    // #2377 — a Swiss archive's procedures, or null: refused, said.
    final procedures = await archiveProcedures();
    if (procedures == null) return null;
    final vatFiles = await vatAccountFiles();
    if (!context.mounted) return null;
    final files = {
      ...vatFiles,
      ...procedures,
      ...await BankReconciliationArchive(
        context,
        ref,
      ).build(workspaceId: workspace.id, year: year),
    };
    // #2377 — every file already handed out for the year, with who and when.
    final exports = await ref
        .read(bookPeriodCommandProvider)
        .exportLog(workspace.id, year);
    final alone = await tillDecidedAloneIn(ref, workspace.id, year);
    if (!context.mounted) return null;
    final integrity = <String, String>{
      for (var i = 0; i < yearInvoices.length; i++)
        yearInvoices[i].id: verdicts[i],
    };
    final vouchers = <String, Map<String, List<int>>>{};
    final filed = <String, FiledVoucher>{};
    for (final invoice in yearInvoices) {
      // #3853 — the stored original, made first if it is missing; an invoice
      // issued before originals were kept renders as before.
      final pdf = filed[invoice.id] = await InvoiceDocumentFlow(context, ref)
          .voucherOf(
            invoice,
            seller: sellerOf(invoice, workspace),
            buyer: buyerOf(invoice, workspace),
            iban: workspaceIban(workspace),
          );
      // #1885 — a document that did not render ends the bundle.
      if (pdf.bytes.isEmpty) return null;
      files['invoices/${pdf.fileName}'] = pdf.bytes;
      vouchers[invoice.id] = {'invoices/${pdf.fileName}': pdf.bytes};
    }
    files.addAll(
      originalsSummaryFiles(withoutOriginal(yearInvoices, filed)),
    ); // #4120 — filed without their original, named
    files['register.csv'] = textBytes(
      buildInvoiceRegisterCsv(yearInvoices, integrity: integrity),
    );
    final events = buildAuditEvents(
      invoices: yearInvoices,
      matches: matches,
      timezone: workspace.timezone,
      ledger: ledger,
      exports: exports,
      decidedAlone: alone,
      memberNames: memberNames,
    );
    files.addAll(
      await readableHandover(vouchers: vouchers, auditEvents: events),
    );
    files['audit-trail.csv'] = textBytes(_auditTrailCsv(events));
    final fecAccounts = fecAccountsOf(
      reference: taxReference,
      journals: journals,
      vat: workspace.vatAccount.isEmpty ? null : workspace.vatAccount,
    );
    if (!context.mounted ||
        !await fecActions.addYearFec(
          files,
          country: country,
          years: archiveYears,
          year: year,
          documents: (
            thirdParties: {fecAccounts.customers},
            fec: () => buildFecFile(
              FecRequest(
                dayOf: workspaceDayOf,
                reference: taxReference,
                currency: workspace.currencyCode,
                invoices: yearInvoices,
                matches: matches,
                company: company,
                accounts: fecAccounts,
                lineText: invoiceLineTextOfBooks(
                  words,
                  yearInvoices,
                  liveAssociation: association,
                ),
                ledger: ledger,
                memberNames: memberNames,
                repartitions: repartitions,
                taxPoints: taxPoints,
              ),
            ),
          ),
        ) ||
        !context.mounted) {
      return null;
    }
    return files;
  }

  Future<void> auditTrailExport() async {
    await runGuarded(
      context,
      domain: 'money',
      message: 'audit trail export failed',
      errorText: l10n.workspaceGenericError,
      action: () async {
        // The ledger is the export year's, read with the invoices in the
        // one source response: never a cached provider.
        // #2377 — the files handed out for the year are accesses too.
        final exports = await ref
            .read(bookPeriodCommandProvider)
            .exportLog(workspace.id, year);
        final alone = await tillDecidedAloneIn(ref, workspace.id, year);
        await save(
          _auditTrailCsv(
            buildAuditEvents(
              invoices: exported,
              matches: matches,
              timezone: workspace.timezone,
              ledger: ledger,
              exports: exports,
              decidedAlone: alone,
              memberNames: memberNames,
            ),
          ),
          named('audit trail'),
        );
      },
    );
  }

  String _auditTrailCsv(List<AuditEvent> events) => buildAuditTrailCsv(
    events: events,
    generatedAt: now,
    workspaceName: workspace.name,
    source: books.revisions,
    currencyCode: workspace.currencyCode,
  );
}
