// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server without a paid sale waiting for its receipt and without goods to be counted: what most pages see.
import 'package:deskilo/features/money/domain/counter_hanging.dart';
import 'package:deskilo/features/stock/domain/goods_to_count.dart';

/// Lists nothing; giving a card payment back is not part of the test that uses it.
class NoHangingSales implements CounterHangingPort {
  const NoHangingSales();

  @override
  Future<List<HangingSale>> hanging(String workspaceId) async => const [];

  @override
  Future<int> giveBack(String workspaceId, {required String requestId, required String receiptId, required String reference, String? approvalId}) =>
      throw UnimplementedError();
}

/// Lists [goods], nothing by default.
class FixedGoodsToCount implements GoodsToCountPort {
  const FixedGoodsToCount([this.goods = const []]);

  final List<GoodsToCount> goods;

  @override
  Future<List<GoodsToCount>> goodsToCount(String workspaceId) async => goods;
}
