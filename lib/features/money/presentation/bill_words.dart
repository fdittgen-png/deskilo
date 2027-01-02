// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a month's bill in the language it is printed in.
import '../../../l10n/app_localizations.dart';
import '../domain/report_data_bill.dart';
import '../domain/statement.dart';
import 'ledger_words.dart';
import 'widgets/month_parts_note.dart' show monthPartWords;

/// The words in the rows of the bill of [statement], from [l10n].
BillWords billWordsOf(AppLocalizations l10n, Statement statement) => BillWords(
      entitlement: l10n.billEntitlement(
        statement.usedHalfDays,
        statement.includedHalfDays,
        statement.openDays,
      ),
      services: l10n.billServices,
      packages: l10n.billPackages,
      serviceFallback: l10n.eventTypeServiceCharge,
      paymentFallback: l10n.eventTypePayment,
      expenseFallback: l10n.ledgerCategoryExpense,
      adjustmentFallback: l10n.ledgerCategoryAdjustment,
      ledger: ledgerWordsOf(l10n),
      eventPayment: l10n.eventTypePayment,
      eventExpense: l10n.eventTypeExpense,
      eventAdjustment: l10n.eventTypeAdjustment,
      settled: l10n.billSettled,
      outstanding: l10n.billOutstanding,
      unverified: l10n.invoiceStatusUnverified,
      incomplete: l10n.billBalanceIncomplete,
      part: (kind, amount) => monthPartWords(l10n, kind, amount),
      onInvoice: l10n.billOnInvoiceNumber('{number}'),
    );
