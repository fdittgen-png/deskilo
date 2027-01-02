// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sentences of a customer's account in the language of the screen.
import '../../../l10n/app_localizations.dart';
import '../domain/ledger_entry_text.dart';

/// The words of [l10n] for the entries the server writes by itself.
LedgerWords ledgerWordsOf(AppLocalizations l10n) =>
    LedgerWords(creditKept: l10n.ledgerCreditKept, tillPayment: l10n.ledgerTillPayment);
