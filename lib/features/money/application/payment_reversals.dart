// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3925 — the payments a provider reversed that wait for someone who sees the
// finances to look at them, and marking one looked at: the one door the
// payments screen uses.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/payment_gateway_repository.dart';
import '../domain/payment_intent.dart';
import '../providers/money_providers.dart';

/// The reversed payments of [workspaceId] nobody has looked at yet: the
/// list the payments screen shows.
Future<List<PaymentIntent>> reversalsAwaitingReview(
  WidgetRef ref,
  String workspaceId,
) => reversalsAwaitingReviewIn(
  ref.read(paymentGatewayRepositoryProvider),
  workspaceId,
);

/// The reversed payments of [workspaceId] in [payments] nobody has looked at
/// yet. One reading for the payments screen and for What needs you, so the
/// line counts what the screen lists.
Future<List<PaymentIntent>> reversalsAwaitingReviewIn(
  PaymentGatewayRepository payments,
  String workspaceId,
) async => [
  for (final p in await payments.fetchPaymentIntents(workspaceId))
    if (p.awaitsReview) p,
];

/// Marks the reversal of [intentId] as looked at.
Future<void> markReversalReviewed(WidgetRef ref, String intentId) =>
    ref.read(paymentGatewayRepositoryProvider).reviewPaymentReversal(intentId);
