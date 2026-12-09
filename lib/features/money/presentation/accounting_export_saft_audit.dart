// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The SAF-T audit file of one accounting export run, generic or Portuguese.
// #669 — the generic file can carry derived postings, which is what makes it
// importable rather than merely readable. Offered, never assumed: it needs an
// account mapping, and inventing one is the thing this feature refuses to do.
// NOT offered for Portugal: under TaxAccountingBasis 'F' the ledger sections
// are not part of the declaration at all, so adding them would break the very
// thing that makes that file valid.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/trace/guarded.dart';
import '../domain/accounting_journals.dart';
import '../domain/invoice_line_text.dart';
import 'accounting_export_journal.dart';
import 'accounting_export_run.dart';
import 'widgets/export_accounts_dialogs.dart';

extension SafTAuditFileExports on AccountingExportRun {
  Future<void> safTExport({required bool portugal}) async {
    String file({SafTLedgerAccounts? accounts, List<Posting>? posted}) =>
        buildSafTFile(
          SafTRequest(
            invoices: exported,
            matches: matches,
            company: company,
            currency: workspace.currencyCode,
            softwareVersion: safTSoftwareVersion,
            createdAt: now,
            lineText: invoiceLineTextOfBooks(
              words,
              exported,
              liveAssociation: association,
            ),
            fallbackDescription: l10n.featureInvoicing,
            profile: portugal ? SafTProfile.portugal : SafTProfile.generic,
            ledgerAccounts: accounts,
            bookPostings: posted,
            reference: taxReference,
            journalCode: journalCodeOf(journals),
          ),
        );
    // #2365 — a local book's ledger is its postings; no mapping is asked.
    if (posted case final journal?) {
      return exportGenericJournal(
        context,
        () async => writtenWith(journal, (b) => file(posted: b.postings)),
        save: (content) => save(content, named('saf-t')),
      );
    }
    SafTLedgerAccounts? postings;
    if (!portugal) {
      final accounts = await showSafTLedgerDialog(
        context,
        initial: fecAccountsOf(
          reference: taxReference,
          journals: journals,
          vat: workspace.vatAccount.isEmpty ? null : workspace.vatAccount,
        ),
      );
      if (!context.mounted) return;
      // The dialog distinguishes "no postings" from "cancelled": a dismissed
      // dialog aborts, choosing documents-only proceeds.
      if (accounts == null) return;
      postings = accounts.withPostings
          ? SafTLedgerAccounts(
              customers: accounts.accounts.customers,
              revenue: accounts.accounts.revenue,
              bank: accounts.accounts.bank,
              vat: accounts.accounts.vat,
              writeOff: accounts.accounts.writeOff,
            )
          : null;
    }
    await runGuarded(
      context,
      domain: 'money',
      message: 'accounting export failed',
      errorText: l10n.workspaceGenericError,
      action: () =>
          save(file(accounts: postings), named(portugal ? 'saft pt' : 'saf-t')),
    );
  }
}
