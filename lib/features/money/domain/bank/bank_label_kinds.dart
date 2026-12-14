// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- what a bank's own label says before the payer: the kind of the movement. Some banks write their whole
// label in one field ("VIR INST <payer> <reason>", "PRLV SEPA <creditor> <reason>", "CB <merchant> <day>"); the kind is
// read from its prefix, the counterparty is what follows it, and the label stays whole as the remittance, so an
// invoice number or a member's name in it is still found. The prefixes are data per country (the country of the
// account's IBAN), longest first; a label of no known prefix is left as the file gave it. Pure Dart.
import 'package:meta/meta.dart';

/// The kinds a bank label names.
enum BankLineKind {
  transfer,
  instantTransfer,
  directDebit,

  /// A direct debit the bank returned unpaid: it reverses an earlier movement.
  returnedDirectDebit,
  card,
  cheque,
  cashWithdrawal,
  fee,
}

/// The label prefixes of a country's banks, by its ISO 3166 code: the longest that starts a label wins.
@visibleForTesting
const Map<String, List<(String, BankLineKind)>> bankLabelPrefixes = {
  'FR': [
    ('VIR INST RE', BankLineKind.instantTransfer),
    ('VIR INST', BankLineKind.instantTransfer),
    ('VIREMENT INSTANTANE', BankLineKind.instantTransfer),
    ('VIR SEPA RECU', BankLineKind.transfer),
    ('VIR SEPA EMIS', BankLineKind.transfer),
    ('VIR SEPA', BankLineKind.transfer),
    ('VIR RECU', BankLineKind.transfer),
    ('VIR EMIS', BankLineKind.transfer),
    ('VIREMENT', BankLineKind.transfer),
    ('VIR', BankLineKind.transfer),
    ('IMPAYE PRLV', BankLineKind.returnedDirectDebit),
    ('IMPAYE', BankLineKind.returnedDirectDebit),
    ('PRLV SEPA', BankLineKind.directDebit),
    ('PRELEVEMENT', BankLineKind.directDebit),
    ('PRLV', BankLineKind.directDebit),
    ('CARTE', BankLineKind.card),
    ('CB', BankLineKind.card),
    ('REM CHQ', BankLineKind.cheque),
    ('REMISE CHEQUE', BankLineKind.cheque),
    ('CHEQUE', BankLineKind.cheque),
    ('CHQ', BankLineKind.cheque),
    ('RETRAIT DAB', BankLineKind.cashWithdrawal),
    ('RETRAIT', BankLineKind.cashWithdrawal),
    ('FRAIS', BankLineKind.fee),
    ('COMMISSION', BankLineKind.fee),
    ('COTIS', BankLineKind.fee),
    ('ABON', BankLineKind.fee),
  ],
};

/// [label] read with the prefixes of [country]: its kind and the counterparty that follows the prefix (empty for a
/// prefix alone); null when no prefix of that country starts it, as a whole word.
({BankLineKind kind, String counterparty})? splitBankLabel(
  String label,
  String country,
) {
  final text = label.trim().replaceAll(RegExp(r'\s+'), ' ');
  final upper = text.toUpperCase();
  final prefixes = [...?bankLabelPrefixes[country.toUpperCase()]]
    ..sort((a, b) => b.$1.length.compareTo(a.$1.length));
  for (final (prefix, kind) in prefixes) {
    if (upper == prefix) return (kind: kind, counterparty: '');
    if (upper.startsWith('$prefix ')) {
      return (kind: kind, counterparty: text.substring(prefix.length).trim());
    }
  }
  return null;
}
