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
import '../domain/bank/bank_statement_check.dart';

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
    required this.check,
  });

  final BankStatement statement;

  /// The active account the file's account name or IBAN names; null when none does.
  final BankAccount? account;
  final List<BankPreviewLine> lines;

  /// Whether the file adds up and follows the last statement of its account.
  final BankStatementCheck check;

  /// How many movements the import will add.
  int get newLines => lines.where((l) => !l.alreadyImported).length;
}

/// The file as the statement it becomes, so that it is checked as the page checks it.
StoredBankStatement _asStored(BankStatement s) => StoredBankStatement(
  id: '',
  format: s.format,
  account: s.account,
  currency: s.currency,
  from: s.from,
  to: s.to,
  lineCount: s.lines.length,
  openCount: s.lines.length,
  openingCents: s.openingCents,
  closingCents: s.closingCents,
);

/// The preview of [statement] for a business whose active [accounts] it may land on, whose earlier statements'
/// movements of the matched account are [earlier], and whose [open] invoices a movement may settle within
/// [windowDays].
BankImportPreview _previewBankImport(
  BankStatement statement, {
  required List<BankAccount> accounts,
  required List<StoredBankLine> earlier,
  required List<StoredBankStatement> statements,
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
        kind: l.kind,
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
    check: BankStatementCheck.of(
      _asStored(statement),
      stored,
      statements,
      sameAccount: account?.knownBy,
    ),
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

/// #5067 -- where a previewed file goes, chosen in its preview: an existing account, or a new one known by the file's
/// account.
sealed class BankImportTarget {
  const BankImportTarget();
}

final class ExistingBankAccount extends BankImportTarget {
  const ExistingBankAccount(this.account);
  final BankAccount account;

  @override
  bool operator ==(Object other) =>
      other is ExistingBankAccount && other.account.id == account.id;

  @override
  int get hashCode => account.id.hashCode;
}

final class NewBankAccount extends BankImportTarget {
  const NewBankAccount();
}

/// #5067 -- what the preview reads and decides: the movements earlier statements of the matched account hold, and the
/// account a file is imported into (taught the file's account name, or added).
class BankImportPreviewCommands {
  const BankImportPreviewCommands(this._statements, this._accounts);

  final BankStatementRepository _statements;
  final BankAccountRepository _accounts;

  /// The preview of [statement] in [workspaceId] for its active [accounts] and [open] invoices.
  Future<BankImportPreview> preview(
    String workspaceId,
    BankStatement statement, {
    required List<BankAccount> accounts,
    required List<OpenInvoice> open,
    required int windowDays,
  }) async {
    final account = accounts
        .where((a) => !a.archived && a.knownBy(statement.account))
        .firstOrNull;
    final earlier = <StoredBankLine>[];
    final statements = await _statements.fetchStatements(workspaceId);
    if (account != null) {
      for (final s in statements) {
        if (!account.knownBy(s.account) ||
            s.to.isBefore(statement.from) ||
            s.from.isAfter(statement.to)) {
          continue;
        }
        earlier.addAll(await _statements.fetchLines(s.id));
      }
    }
    return _previewBankImport(
      statement,
      accounts: accounts,
      earlier: earlier,
      statements: statements,
      open: open,
      windowDays: windowDays,
    );
  }

  /// The account to import [statement] into for [target]: an existing one known by the file's account as it is, one
  /// taught that name, or a new one known by it (the server then finds it by that name, so null). Throws
  /// [BankAccountRefused] when the account cannot be saved as asked.
  Future<String?> accountFor(
    String workspaceId,
    BankStatement statement,
    BankImportTarget target,
  ) async {
    switch (target) {
      case ExistingBankAccount(:final account)
          when account.knownBy(statement.account):
        return account.id;
      case ExistingBankAccount(:final account):
        await _accounts.save(
          workspaceId,
          BankAccount(
            id: account.id,
            name: account.name,
            iban: account.iban,
            identifiers: account.identifiers,
            aliases: [...account.aliases, statement.account],
            currency: account.currency,
            bookAccountId: account.bookAccountId,
          ),
        );
        return account.id;
      case NewBankAccount():
        final iban =
            RegExp(r'^[A-Z]{2}\d{2}[A-Z0-9]{8,30}$').hasMatch(statement.account)
            ? statement.account
            : '';
        await _accounts.save(
          workspaceId,
          BankAccount(
            id: '',
            name: statement.account,
            iban: iban,
            identifiers: iban.isEmpty ? [statement.account] : const [],
            currency: statement.currency,
          ),
        );
        return null;
    }
  }
}
