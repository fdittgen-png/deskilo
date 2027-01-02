// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments that left an invoice open, for What needs you and for the page of the invoice.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_payments_left_open.dart';
import '../domain/payment_left_open.dart';
import 'credit_providers.dart' show moneyClientProvider;

/// Who answers which payments left an invoice open.
final paymentsLeftOpenReaderProvider = Provider<PaymentsLeftOpenReader>(
  (ref) => SupabasePaymentsLeftOpen(ref.watch(moneyClientProvider)),
);

/// The payments of a business that left an invoice open. Asked only for somebody who may match payments.
final paymentsLeftOpenProvider = FutureProvider.autoDispose.family<List<PaymentLeftOpen>, String>(
  (ref, workspaceId) => ref.watch(paymentsLeftOpenReaderProvider).leftOpen(workspaceId),
  name: 'paymentsLeftOpenProvider',
);
