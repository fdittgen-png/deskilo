// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person decides about a payout that holds payments recorded by hand.
import '../domain/bank/bank_records.dart';

/// Explains a payout with the payments it holds, and takes that back.
class BankRecordedPaymentCommands {
  const BankRecordedPaymentCommands(this._repository);

  final BankStatementRepository _repository;

  /// [line] paid out [payments]; [feeCents] is the fee the service kept, [feeBillId] the bill that fee stands in already.
  Future<BankLineStatus?> match(
    StoredBankLine line, {
    required List<RecordedPayment> payments,
    required String requestId,
    int? feeCents,
    String? feeBillId,
  }) => _repository.matchRecordedPayments(
    line.id,
    paymentIds: [for (final p in payments) p.id],
    feeCents: feeCents,
    feeBillId: feeBillId,
    requestId: requestId,
  );

  /// Every payment [line] holds, and the fee booked with them, taken back for [reason].
  Future<BankLineStatus?> undo(StoredBankLine line, {required String reason, required String requestId}) =>
      _repository.unmatchRecordedPayments(line.id, reason: reason, requestId: requestId);
}
