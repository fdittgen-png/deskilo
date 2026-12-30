// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person says about a payment a provider gave back: the one door of the
// payments screen and of the page of a payment.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/saved_to.dart';
import '../domain/payment_adjustment.dart';
import '../domain/reported_payment.dart';
import '../providers/money_providers.dart';

/// Marks the reversal of [intentId] as looked at, on a server that keeps no
/// single records, and has every reading of the payments asked again.
Future<void> markReversalReviewed(WidgetRef ref, String intentId) async {
  final saved = SavedTables(ref, const ['payment_intents']);
  await ref.read(paymentGatewayRepositoryProvider).reviewPaymentReversal(intentId);
  await saved.readAgain();
}

/// Says of [record] what it was, and has every reading of the payments asked
/// again. The records follow their payment, so its table stands for both.
Future<ReportedPayment> sayWhatRecordWas(WidgetRef ref, PaymentAdjustment record, AdjustmentStatement statement) async {
  final saved = SavedTables(ref, const ['payment_intents']);
  final payment = await ref.read(paymentGatewayRepositoryProvider).sayWhatItWas(record, statement);
  await saved.readAgain();
  return payment;
}
