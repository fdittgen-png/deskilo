// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person says about a payment a provider gave back: the one door of the
// payments screen and of the page of a payment.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/codes/dk_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/payment_gateway_repository.dart';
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
enum SayingEnded {
  saved,

  /// The provider changed the record meanwhile: it is judged again as it is now.
  changedMeanwhile,

  /// The credit note or the refund it names is gone, or is another customer's.
  documentGone,

  /// No answer came: nobody knows whether it was saved. The same answer again is kept only once.
  unanswered,
  refused,
}

/// How it ended, the record as it is now, and what a refusal was, for its own words.
typedef Saying = ({SayingEnded ended, PaymentAdjustment record, Object? refusal});

/// Says of [record] of the payment [intentId] what it was, and has every reading of the payments asked again. The
/// records follow their payment, so its table stands for both. A record the provider changed meanwhile comes back as it
/// is now; otherwise [record] itself does.
Future<Saying> sayWhatRecordWas(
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
    TraceLogger.instance.log(TraceLevel.warn, 'money', 'the answer about a payment was not taken', error: e, stackTrace: st);
    if (writeMayBeSaved(e)) return (ended: SayingEnded.unanswered, record: record, refusal: null);
    if (serverErrorDetails(e) == documentGoneDetail) {
      // the list to choose from is read again
      await saved.readAgain();
      return (ended: SayingEnded.documentGone, record: record, refusal: null);
    }
    if (serverErrorCode(e) != DkCode.dkw02) return (ended: SayingEnded.refused, record: record, refusal: e);
    await saved.readAgain();
    final now = await _readNow(repository, workspaceId, intentId, record);
    // changed, and not to be read at this moment: nothing was saved, and there is no newer state to name
    if (now == null) return (ended: SayingEnded.refused, record: record, refusal: null);
    return (ended: SayingEnded.changedMeanwhile, record: now, refusal: null);
  }
  await saved.readAgain();
  return (ended: SayingEnded.saved, record: record, refusal: null);
}

/// [record] as the server has it now, or null when that cannot be read.
Future<PaymentAdjustment?> _readNow(
  PaymentGatewayRepository repository,
  String workspaceId,
  String intentId,
  PaymentAdjustment record,
) async {
  try {
    final payment = await repository.fetchPaymentReport(workspaceId, intentId);
    return payment?.records.where((r) => r.id == record.id).firstOrNull;
  } on Object catch (e, st) {
    TraceLogger.instance.log(TraceLevel.warn, 'money', 'the changed record was not read', error: e, stackTrace: st);
    return null;
  }
}
