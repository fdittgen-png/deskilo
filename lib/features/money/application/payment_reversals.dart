// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person says about a payment a provider gave back: the one door of the
// payments screen and of the page of a payment.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/reported_payment.dart';
import '../providers/money_providers.dart';

/// Marks the reversal of [intentId] as looked at, on a server that keeps no
/// single records, and has every reading of the payments asked again.
Future<void> markReversalReviewed(WidgetRef ref, String intentId) async {
  final saved = SavedTables(ref, const ['payment_intents']);
  await ref.read(paymentGatewayRepositoryProvider).reviewPaymentReversal(intentId);
  await saved.readAgain();
}

/// How saying what a record was ended.
enum SayingEnded { saved, changedMeanwhile, refused }

/// Says of [record] of the payment [intentId] what it was, and has every reading of the payments asked again. The
/// records follow their payment, so its table stands for both. A record the provider changed meanwhile comes back as it
/// is now; otherwise [record] itself does.
Future<(SayingEnded, PaymentAdjustment)> sayWhatRecordWas(
  WidgetRef ref, {
  required String workspaceId,
  required String intentId,
  required PaymentAdjustment record,
  required AdjustmentStatement statement,
}) async {
  final saved = SavedTables(ref, const ['payment_intents']);
  final repository = ref.read(paymentGatewayRepositoryProvider);
  try {
    await repository.sayWhatItWas(record, statement);
  } on Object catch (e, st) {
    TraceLogger.instance.log(TraceLevel.warn, 'money', 'the answer about a payment was refused', error: e, stackTrace: st);
    if (serverErrorCode(e) != DkCode.dkw02) return (SayingEnded.refused, record);
    await saved.readAgain();
    final now = await repository.fetchPaymentReport(workspaceId, intentId);
    return (SayingEnded.changedMeanwhile, now?.records.where((r) => r.id == record.id).firstOrNull ?? record);
  }
  await saved.readAgain();
  return (SayingEnded.saved, record);
}
