// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- what a bank file will bring, shown before anything is written: the account it lands on (the one known by
// the file's account name or IBAN, else none and the person adds or chooses one), and each movement with what it
// may settle and whether an earlier statement of that account already holds it (an overlapping file imports each
// movement once). The proposals are the reconciliation's own (BankWorkList); nothing here is trusted by the server.
import 'package:meta/meta.dart';

import '../domain/bank/bank_match.dart';
import '../domain/bank/bank_records.dart';
import '../domain/bank/bank_statement.dart';

/// One movement of the file as the preview shows it.
@immutable
class BankPreviewLine {
  const BankPreviewLine(
    this.line, {
    this.proposal,
    this.alreadyImported = false,
  });

  final BankLine line;

  /// The strongest invoice the movement may settle; null when none.
  final BankMatchSuggestion? proposal;

  /// An earlier statement of the account holds this movement: importing adds it once, not twice.
  final bool alreadyImported;
}

/// What a file will bring.
@immutable
class BankImportPreview {
  const BankImportPreview({
    required this.statement,
    required this.account,
    required this.lines,
  });

  final BankStatement statement;

  /// The active account the file's account name or IBAN names; null when none does.
  final BankAccount? account;
  final List<BankPreviewLine> lines;

  /// How many movements the import will add.
  int get newLines => lines.where((l) => !l.alreadyImported).length;
}

/// The preview of [statement] for a business whose active [accounts] it may land on, whose earlier statements'
/// movements of the matched account are [earlier], and whose [open] invoices a movement may settle within
/// [windowDays].
BankImportPreview previewBankImport(
  BankStatement statement, {
  required List<BankAccount> accounts,
  required List<StoredBankLine> earlier,
  required List<OpenInvoice> open,
  required int windowDays,
}) {
  final account = accounts
      .where((a) => !a.archived && a.knownBy(statement.account))
      .firstOrNull;
  final stored = [
    for (final l in statement.lines)
      StoredBankLine(
        id: 'preview-${l.position}',
        position: l.position,
        bookingDate: l.bookingDate,
        valueDate: l.valueDate,
        amountCents: l.amountCents,
        currency: l.currency,
        status: BankLineStatus.open,
        transactionId: l.transactionId,
        counterpartyName: l.counterpartyName,
        counterpartyIban: l.counterpartyIban,
        reference: l.reference,
        endToEndId: l.endToEndId,
        remittance: l.remittance,
      ),
  ];
  final work = BankWorkList(stored, open, windowDays: windowDays);
  final held = {
    for (final e in earlier)
      _movementKey(e.transactionId, e.bookingDate, e.amountCents, e.remittance),
  };
  return BankImportPreview(
    statement: statement,
    account: account,
    lines: [
      for (final (i, l) in statement.lines.indexed)
        BankPreviewLine(
          l,
          proposal: work.items[i].suggestions.firstOrNull,
          alreadyImported: held.contains(
            _movementKey(
              l.transactionId,
              l.bookingDate,
              l.amountCents,
              l.remittance,
            ),
          ),
        ),
    ],
  );
}

/// A movement's identity across statements: the bank's own id when it gives one, else its day, amount and text.
String _movementKey(
  String transactionId,
  DateTime day,
  int amountCents,
  String remittance,
) => transactionId.isNotEmpty
    ? 'id:$transactionId'
    : 'm:${day.toIso8601String()}|$amountCents|$remittance';
