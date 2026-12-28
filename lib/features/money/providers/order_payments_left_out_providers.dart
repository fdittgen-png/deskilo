// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_order_payments_left_out.dart';
import '../domain/order_payments_left_out.dart';
import 'credit_providers.dart';

export '../domain/order_payments_left_out.dart';

/// Who lists the payments on orders without a document; the Demo lists its own.
final orderPaymentsLeftOutReaderProvider = Provider<OrderPaymentsLeftOutReader>(
  (ref) => SupabaseOrderPaymentsLeftOut(ref.watch(moneyClientProvider)),
);

/// The payments on orders without a document in a period: the one reading behind every page that lists them.
final orderPaymentsLeftOutProvider = FutureProvider.autoDispose.family<List<OrderPaymentLeftOut>, OrderPaymentsPeriod>(
  (ref, period) => ref.watch(orderPaymentsLeftOutReaderProvider).read(period),
  name: 'orderPaymentsLeftOutProvider',
);
