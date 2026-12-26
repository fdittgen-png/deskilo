// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/payment_intent.dart';
import 'money_queries_providers.dart';

/// The payments of a workspace a provider reversed that nobody has looked at
/// yet.
///
/// One kept reading for the payments screen and for What needs you: the line
/// counts what the screen lists, and the list of What needs you, which is put
/// together again at each answer of its parts, does not ask the server again.
final paymentReversalsProvider = FutureProvider.autoDispose
    .family<List<PaymentIntent>, String>(
      (ref, workspaceId) => ref
          .watch(paymentGatewayRepositoryProvider)
          .fetchReversalsAwaitingReview(workspaceId),
      name: 'paymentReversalsProvider',
    );
