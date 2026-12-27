// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3925 — marking a payment a provider reversed as looked at: the one door
// the payments screen uses.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/realtime/saved_to.dart';
import '../providers/money_providers.dart';

/// Marks the reversal of [intentId] as looked at, and has every reading of
/// the payments asked again.
Future<void> markReversalReviewed(WidgetRef ref, String intentId) async {
  final saved = SavedTables(ref, const ['payment_intents']);
  await ref.read(paymentGatewayRepositoryProvider).reviewPaymentReversal(intentId);
  await saved.readAgain();
}
