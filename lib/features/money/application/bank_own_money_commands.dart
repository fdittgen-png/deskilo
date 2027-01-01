// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person decides about the owner's own money on a movement of the bank.
import '../domain/bank/bank_records.dart';

/// Books what is left of a movement as own money.
class BankOwnMoneyCommands {
  const BankOwnMoneyCommands(this._repository);

  final BankStatementRepository _repository;

  /// What is left of [line] is money the owner put in, or took out. The server refuses what may not be booked.
  Future<BankLineStatus?> book(StoredBankLine line, {required String note, required String requestId}) =>
      _repository.bookOwnMoney(line.id, note: note.trim(), requestId: requestId);
}
