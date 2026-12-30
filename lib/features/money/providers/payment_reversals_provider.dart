// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/reported_payment.dart';
import 'money_queries_providers.dart';

/// The payments of a workspace with a refund, a dispute or a fee that nobody
/// has explained yet.
///
/// One kept reading for the payments screen and for What needs you: the line
/// counts what the screen lists, and the list of What needs you, which is put
/// together again at each answer of its parts, does not ask the server again.
final paymentReversalsProvider = FutureProvider.autoDispose
    .family<WaitingReports, String>(
      (ref, workspaceId) => ref
          .watch(paymentGatewayRepositoryProvider)
          .fetchWaitingReports(workspaceId),
      name: 'paymentReversalsProvider',
    );

/// Every payment of a workspace its provider reported something about.
final paymentReportsProvider = FutureProvider.autoDispose
    .family<List<ReportedPayment>, String>(
      (ref, workspaceId) => ref
          .watch(paymentGatewayRepositoryProvider)
          .fetchPaymentReports(workspaceId),
      name: 'paymentReportsProvider',
    );

/// One payment with its records, for its page; null where it cannot be shown
/// to the reader.
final paymentReportProvider = FutureProvider.autoDispose
    .family<ReportedPayment?, ({String workspaceId, String intentId})>(
      (ref, key) => ref
          .watch(paymentGatewayRepositoryProvider)
          .fetchPaymentReport(key.workspaceId, key.intentId),
      name: 'paymentReportProvider',
    );
