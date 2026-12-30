// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/providers/operation_context_providers.dart';
import '../data/supabase_goods_to_count.dart';
import '../domain/goods_to_count.dart';

/// The goods to be counted on the server; the Demo and the tests replace it.
final goodsToCountPortProvider = Provider<GoodsToCountPort>((ref) => SupabaseGoodsToCount(ref.watch(selectedWorkspaceClientProvider)));

/// What paid sales could not take from the stock and nobody has counted since: read again after a count and a sale.
final goodsToCountProvider = FutureProvider.autoDispose.family<List<GoodsToCount>, String>(
  (ref, workspaceId) => ref.watch(goodsToCountPortProvider).goodsToCount(workspaceId),
  retry: (_, _) => null,
  name: 'goodsToCountProvider',
);
