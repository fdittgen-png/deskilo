// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- what a bank's own label says before the payer: the kind of the movement. Some banks write their whole
// label in one field ("VIR INST <payer> <reason>", "PRLV SEPA <creditor> <reason>", "CB <merchant> <day>"); the kind is
// read from its prefix, the counterparty is what follows it, and the label stays whole as the remittance, so an
// invoice number or a member's name in it is still found. The prefixes are data per country (the country of the
// account's IBAN, the country add-on's conventions), longest first; a label of no known prefix is left as the file
// gave it. Pure Dart.
import '../../../../core/jurisdiction/installed_bank_statements.dart';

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

/// [label] read with the prefixes of [country]: its kind and the counterparty that follows the prefix (empty for a
/// prefix alone); null when no prefix of that country starts it, as a whole word.
({BankLineKind kind, String counterparty})? splitBankLabel(
  String label,
  String country,
) {
  final text = label.trim().replaceAll(RegExp(r'\s+'), ' ');
  final upper = text.toUpperCase();
  for (final (prefix, name) in bankLabelPrefixesOf(country)) {
    final kind = BankLineKind.values.asNameMap()[name];
    if (kind == null) continue;
    if (upper == prefix) return (kind: kind, counterparty: '');
    if (upper.startsWith('$prefix ')) {
      return (kind: kind, counterparty: text.substring(prefix.length).trim());
    }
  }
  return null;
}
