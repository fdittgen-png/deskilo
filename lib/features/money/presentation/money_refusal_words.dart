// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4413 -- the bank statement codes (0603, 0650, 0657, 0660) and the
// accounting connection codes (#2370) with their words, registered with the
// core table (lib/core/trace/feature_refusals.dart) at start.
import 'dart:convert';

import '../../../core/codes/dk_code.dart';
import '../../../core/trace/feature_refusals.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/purchase_match.dart';

/// Registers the bank's and the accounting connection's words.
void registerMoneyRefusals() => FeatureRefusals.register(_moneyWords);

String? _moneyWords(AppLocalizations l10n, String code, String? details) =>
    switch (code) {
      // DKA01: the issuer was connected meanwhile, by someone else.
      DkCode.dka01 => l10n.refusalChangedMeanwhile,
      DkCode.dka02 => l10n.refusalAccountingClosed,
      DkCode.dka03 => l10n.refusalAccountingValue,
      // #4531 (1029): an account or item map whose role no account of the chart carries.
      DkCode.dka04 => l10n.refusalAccountingMapAccount,
      DkCode.dkb01 => l10n.refusalBankLineDecided,
      DkCode.dkb02 => l10n.refusalBankLineRefused,
      DkCode.dkb03 => l10n.refusalBankFileRefused,
      DkCode.dkb04 => l10n.refusalBankMatchBeyondLink,
      DkCode.dkb05 => l10n.refusalBankMatchSeveralPayments,
      DkCode.dkb06 => l10n.refusalBankMatchClosedPeriod,
      DkCode.dkb07 => l10n.refusalBankMatchUndoLaterFirst,
      // #4492 (0978): a goods movement or a payment dated inside a closed period of the books.
      DkCode.dkb08 => l10n.refusalBooksClosedPeriodDated,
      // #4479 (0994): the VAT treatment of an expense is not accepted (a rate that is not the space's, a supplier abroad's VAT with a rate of the space).
      DkCode.dkv02 => l10n.refusalExpenseVat,
      // #4512 (0998): an expense category that is unknown, retired or not the business's own.
      DkCode.dkx01 => l10n.refusalExpenseCategory,
      // #4518 (1003): a supplier contact, its role or its terms are refused.
      DkCode.dkx02 => l10n.refusalSupplierContact,
      // #4522 (1013): a payment-term profile that is unknown, retired or not the business's own, or a value of it refused.
      DkCode.dkx03 => l10n.refusalPaymentTermProfile,
      // #4529 (1018): a service category that is unknown, retired or not the business's own.
      DkCode.dkx04 => l10n.refusalServiceCategory,
      // #4532 (1027): an accounting export profile that is unknown or not the business's own, or a value of it refused.
      DkCode.dkx05 => l10n.refusalAccountingExportProfile,
      // #4539: a country, a currency or a language of the master data that its reference does not hold; the detail names the field.
      DkCode.dkx08 => l10n.refusalMasterReference,
      // #4534 (1036): a privacy record or notice refused (DKX06), a retention hold refused (DKX07): the reason is in the detail.
      DkCode.dkx06 => l10n.refusalPrivacyRecord,
      DkCode.dkx07 => l10n.refusalRetentionHold,
      // #4533 (1038): a VAT return refused for its state (filed, overlapping a filed one, a period that is no period, a business not VAT
      // registered) or changed outside its commands; the detail names which.
      DkCode.dkv04 => l10n.refusalVatReturn,
      _ => _purchaseControlWords(l10n, code, details),
    };

/// #4968 (1152): a supplier invoice reference already held, a payable held for its variance, a release without its
/// reason, and a receipt line refused (its detail names the line and the problem, purchase_match.dart).
String? _purchaseControlWords(AppLocalizations l10n, String code, String? details) => switch (code) {
  DkCode.dkx09 => l10n.refusalSupplierReferenceTaken,
  DkCode.dkx10 => l10n.refusalPayableHeld,
  DkCode.dkx11 =>
    _detailOf(details)['problem'] == 'self' ? l10n.refusalPayableReleaseSelf : l10n.refusalPayableRelease,
  DkCode.dkx12 => _receiptLineWords(l10n, details),
  _ => null,
};

/// The refusal's JSON detail as a map; empty when there is none or it is not JSON.
Map<String, Object?> _detailOf(String? details) {
  Object? said;
  try {
    said = details == null ? null : jsonDecode(details);
  } on FormatException {
    // trace-exempt: a detail that is not JSON is read as no detail
    said = null;
  }
  return said is Map<String, Object?> ? said : const <String, Object?>{};
}

String _receiptLineWords(AppLocalizations l10n, String? details) {
  final m = _detailOf(details);
  final line = '${m['line_no'] ?? ''}';
  return ReceiptLineProblem.fromWire(m['problem'] as String?) == ReceiptLineProblem.reason
      ? l10n.refusalReceiptRejectionReason(line)
      : l10n.refusalReceiptQuantities(line);
}
