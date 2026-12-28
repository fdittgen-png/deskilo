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

/// The answers a person gives about goods abroad.
final goodsAbroadCommandsProvider = Provider<GoodsAbroadCommands>(
  (ref) => GoodsAbroadCommands(ref.watch(goodsAbroadRepositoryProvider)),
);
