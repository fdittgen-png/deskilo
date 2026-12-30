// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person decides about cash of a till that arrived at the bank.
import '../domain/bank/bank_records.dart';
import 'bank_till_card_commands.dart';

/// Matches money in to the cash a till sent to the bank, and takes the match back.
class BankTillDepositCommands {
  const BankTillDepositCommands(this._repository);

  final BankStatementRepository _repository;

  /// The same decisions for the card sales of the tills.
  BankTillCardCommands get cards => BankTillCardCommands(_repository);

  /// Money in [line] is the cash the closing [sessionId] sent to the bank: the smaller of what is left of both.
  Future<BankLineStatus?> match(StoredBankLine line, {required String sessionId, required String requestId}) =>
      _repository.matchTillDeposit(line.id, sessionId: sessionId, requestId: requestId);

  /// Every deposit that [line] carries, taken back for [reason].
  Future<BankLineStatus?> undo(StoredBankLine line, {required String reason, required String requestId}) =>
      _repository.unmatchTillDeposit(line.id, reason: reason, requestId: requestId);
}
