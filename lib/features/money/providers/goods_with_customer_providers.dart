// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What of invoiced goods is with a customer: of one invoice, and of a customer's cancelled invoices.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_goods_with_customer.dart';
import '../domain/goods_with_customer.dart';
import 'credit_providers.dart' show moneyClientProvider;

// what a customer has is what the deliveries brought: whoever keeps the one keeps the other
export '../domain/goods_with_customer.dart';
// a cancellation asks about the goods of an invoice and of a credit note alike
export 'credit_note_goods_providers.dart';
export 'goods_delivery_providers.dart';

/// Reads the goods and drafts their invoice.
final goodsWithCustomerPortProvider = Provider<GoodsWithCustomerPort>(
  (ref) => SupabaseGoodsWithCustomer(ref.watch(moneyClientProvider)),
);

/// The goods of one invoice that are with its customer, for the question of its cancellation; null where the server does
/// not ask it. A failure stays one: it never reads as "no goods".
final goodsOfInvoiceProvider = FutureProvider.autoDispose
    .family<List<GoodsWithCustomer>?, ({String workspaceId, String invoiceId})>(
      (ref, key) => ref.watch(goodsWithCustomerPortProvider).ofInvoice(key.workspaceId, key.invoiceId),
      retry: (_, _) => null,
      name: 'goodsOfInvoiceProvider',
    );

/// What a customer keeps of cancelled invoices, "delivered, not invoiced".
final goodsWithCustomerProvider = FutureProvider.autoDispose
    .family<List<GoodsWithCustomer>?, ({String workspaceId, String memberId})>(
      (ref, key) => ref.watch(goodsWithCustomerPortProvider).ofCustomer(key.workspaceId, key.memberId),
      retry: (_, _) => null,
      name: 'goodsWithCustomerProvider',
    );
