// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the app sends when a buyer changes its answer about refused goods, and how it reads the server's refusals.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/application/purchase_goods_again.dart';
import 'package:deskilo/features/money/data/supabase_purchase_order_repository.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/order_deposit_server.dart';

void main() {
  test('the order, the line, the exact quantity and the request go out; both refusals are read by their reason', () async {
    final server = OrderDepositServer();
    for (final (code, details, reason) in [
      (DkCode.dkg32, {'reason': 'linked'}, PurchaseGoodsAgainRefusal.linked),
      (DkCode.dkx12, {'problem': 'came_again', 'line_no': 2}, PurchaseGoodsAgainRefusal.cameAgain),
      (DkCode.dkx12, {'problem': 'another'}, null),
    ]) {
      server.answers['purchase_order_goods_again_v1'] = (_) => refusal(code, details: details);
      Object? refused;
      try {
        await SupabasePurchaseOrderRepository(server.client).goodsAgain('ws-1', 'p-1', 2, ExactQuantity.parse('1.5'), 'r-1');
      } on Object catch (e) {
        refused = e;
      }
      expect(refused, isNotNull);
      expect(PurchaseGoodsAgainRefusal.of(refused!), reason);
    }
    expect(server.sent('purchase_order_goods_again_v1').first, {
      'p_workspace_id': 'ws-1',
      'p_order_id': 'p-1',
      'p_line_no': 2,
      'p_quantity': '1.5',
      'p_request_id': 'r-1',
    });
  });
}
