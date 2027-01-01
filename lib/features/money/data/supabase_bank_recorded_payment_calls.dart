// SPDX-License-Identifier: AGPL-3.0-or-later
import '../domain/bank/bank_records.dart';

/// The payout of a payment service for payments recorded by hand: matched and taken back by one command each.
mixin SupabaseBankRecordedPaymentCalls implements BankStatementRepository {
  /// A write's answer: the line's status, or null when it is one this build does not know (#3913).
  Future<BankLineStatus?> bankLineStatus(String fn, Map<String, Object?> params);

  @override
  Future<BankLineStatus?> matchRecordedPayments(
    String lineId, {
    required List<String> paymentIds,
    required String requestId,
    int? feeCents,
    String? feeBillId,
  }) => bankLineStatus('match_bank_line_recorded_v1', {
    'p_line_id': lineId,
    'p_payments': paymentIds,
    'p_fee_cents': feeCents,
    'p_fee_purchase_id': feeBillId,
    'p_request_id': requestId,
  });

  @override
  Future<BankLineStatus?> unmatchRecordedPayments(String lineId, {required String reason, required String requestId}) =>
      bankLineStatus('unmatch_bank_line_recorded_v1', {'p_line_id': lineId, 'p_reason': reason, 'p_request_id': requestId});
}
