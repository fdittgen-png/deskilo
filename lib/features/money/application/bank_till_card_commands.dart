// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person decides about card sales of a till that the bank paid.
import '../domain/bank/bank_records.dart';

/// Closes card sales with the movement that paid them, and takes that back.
class BankTillCardCommands {
  const BankTillCardCommands(this._repository);

  final BankStatementRepository _repository;

  /// [line] paid the card sales of [days]; [feeCents] is what the bank kept, [restOpen] that the rest is still to come.
  Future<BankLineStatus?> match(
    StoredBankLine line, {
    required List<TillCardDay> days,
    required bool restOpen,
    required String requestId,
    int? feeCents,
  }) => _repository.matchTillCards(line.id, days: days, feeCents: feeCents, restOpen: restOpen, requestId: requestId);

  /// Every day [line] paid, and the charge, taken back for [reason].
  Future<BankLineStatus?> undo(StoredBankLine line, {required String reason, required String requestId}) =>
      _repository.unmatchTillCards(line.id, reason: reason, requestId: requestId);
}
