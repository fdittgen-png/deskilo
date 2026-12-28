// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Writing what is missing before goods that cross a border can be invoiced.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../application/goods_abroad_commands.dart';
import '../data/supabase_goods_abroad_repository.dart';
import '../domain/goods_abroad.dart';
import 'credit_providers.dart' show moneyClientProvider;

/// Where a confirmed home VAT and a missing country are written.
final goodsAbroadRepositoryProvider = Provider<GoodsAbroadRepository>(
  (ref) => SupabaseGoodsAbroadRepository(ref.watch(moneyClientProvider)),
);

/// What can be said of goods on an invoice written free for a customer.
final freeInvoiceGoodsProvider = FutureProvider.autoDispose
    .family<GoodsAbroad?, ({String workspaceId, String subjectId})>(
      name: 'freeInvoiceGoodsProvider',
      (ref, customer) => ref.watch(goodsAbroadRepositoryProvider).ofFreeInvoice(customer.workspaceId, customer.subjectId),
    );

/// Who said that the home VAT is right for the goods of an invoice.
final invoiceHomeVatProvider = FutureProvider.autoDispose
    .family<List<GoodsHomeVatSaid>, ({String workspaceId, String invoiceId})>(
      name: 'invoiceHomeVatProvider',
      (ref, invoice) => ref.watch(goodsAbroadRepositoryProvider).saidOnInvoice(invoice.workspaceId, invoice.invoiceId),
    );

/// The answers a person gives about goods abroad.
final goodsAbroadCommandsProvider = Provider<GoodsAbroadCommands>(
  (ref) => GoodsAbroadCommands(ref.watch(goodsAbroadRepositoryProvider)),
);
