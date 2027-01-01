// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a posting's event, as the transfers list and the Swiss
// journal's Text column name it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../l10n/app_localizations.dart';

/// The words of [kind].
String postingKindLabel(AppLocalizations l10n, PostingKind kind) =>
    switch (kind) {
      PostingKind.invoice => l10n.invoicePdfTitle,
      PostingKind.creditNote => l10n.acctKindCreditNote,
      PostingKind.receipt => l10n.acctKindReceipt,
      PostingKind.refund => l10n.eventTypeRefund,
      PostingKind.writeOff => l10n.acctKindWriteOff,
      PostingKind.expense => l10n.acctKindExpense,
      PostingKind.supplierBill => l10n.acctKindSupplierBill,
      PostingKind.supplierBillWithdrawn => l10n.acctKindSupplierBillWithdrawn,
      PostingKind.supplierCreditNote => l10n.acctKindSupplierCreditNote,
      PostingKind.supplierPayment => l10n.acctKindSupplierPayment,
      PostingKind.vatRelease => l10n.acctKindVatRelease,
      PostingKind.memberReceipt => l10n.acctKindMemberReceipt,
      PostingKind.acquisitionTax => l10n.acctKindAcquisitionTax,
      PostingKind.bankCost => l10n.acctKindBankCost,
      PostingKind.bankIncome => l10n.acctKindBankIncome,
      PostingKind.ownMoneyIn => l10n.acctKindOwnMoneyIn,
      PostingKind.ownMoneyOut => l10n.acctKindOwnMoneyOut,
      PostingKind.reimbursement => l10n.acctKindReimbursement,
      PostingKind.tillDay => l10n.acctKindTillDay,
      PostingKind.tillCorrection => l10n.acctKindTillCorrection,
      PostingKind.tillRefund => l10n.acctKindTillRefund,
      PostingKind.tillPayment => l10n.acctKindTillPayment,
      PostingKind.tillPaymentReversed => l10n.acctKindTillPaymentReversed,
      PostingKind.tillDeposit => l10n.acctKindTillDeposit,
      PostingKind.tillCards => l10n.acctKindTillCards,
    };

/// What the till adds to the text of the entry [p]: the receipts it sums up and
/// the day of the sale when it is booked later, each after a comma. '' for an
/// entry that has neither.
String postingTillText(AppLocalizations l10n, Posting p) => [
  if (p.receipts case final r?) ', ${l10n.acctTillReceipts(r.count, r.first, r.last)}',
  if (p.soldOn case final day?) ', ${l10n.acctTillSoldOn(dmy(day, separator: '.'))}',
].join();

/// The text of the entry [p] in a file: its number, its event and what the till
/// adds.
String postingText(AppLocalizations l10n, Posting p) =>
    '${p.documentNumber} ${postingKindLabel(l10n, p.kind)}${postingTillText(l10n, p)}';
