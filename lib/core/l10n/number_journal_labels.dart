// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The name of a number series, as the Numbering screen shows it, for every
// place that names one: the screen itself, the procedure document and an
// assistant's proposal to change a series. A series this app does not know is
// named neutrally, never as one it knows.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../l10n/app_localizations.dart';

/// The name of the series that numbers [journal].
String numberJournalLabel(AppLocalizations l10n, NumberJournal journal) => switch (journal) {
  NumberJournal.invoice => l10n.featureInvoicing,
  NumberJournal.creditNote => l10n.numberSequenceJournalCreditNote,
  NumberJournal.vatDeclaration => l10n.numberSequenceJournalVatDeclaration,
  NumberJournal.member => l10n.numberSequenceJournalMember,
  NumberJournal.payment => l10n.invoicePdfPayments,
  NumberJournal.quote => l10n.numberSequenceJournalQuote,
  NumberJournal.order => l10n.ordersTitle,
  NumberJournal.purchaseOrder => l10n.numberSequenceJournalPurchaseOrder,
  NumberJournal.unknown => l10n.numberSequenceJournalUnknown,
};
