// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When a sales order can be cancelled, what is said when the buyer's own order is done, and what is read again once goods came back to
// be sent again: on this device after its own return, on another one when the app is opened again.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/money/data/supabase_customer_order_repository.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/money/providers/realtime_invalidations.dart';
import 'package:deskilo/features/money/providers/sales_list_providers.dart';
import 'package:deskilo/features/stock/providers/realtime_invalidations.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/order_deposit_server.dart';

/// A confirmed order of 8, of which [delivered] still count as delivered.
CustomerOrder _order(String delivered, {OrderStatus status = OrderStatus.confirmed}) => CustomerOrder(
  id: 'o1',
  subjectId: 'c1',
  reference: 'A-1',
  status: status,
  revisions: const [],
  delivery: OrderDelivery(
    state: delivered == '0' ? OrderDeliveryState.none : OrderDeliveryState.partial,
    lines: [
      OrderDeliveryLine(
        lineId: 'l1',
        ordered: ExactQuantity.parse('8'),
        delivered: ExactQuantity.parse(delivered),
        left: ExactQuantity.parse('8') - ExactQuantity.parse(delivered),
      ),
    ],
  ),
);

void main() {
  test('an order whose goods are all back to be sent again can be cancelled, not while something of a delivery counts', () {
    expect(_order('0').cancellable, isTrue);
    expect(_order('5').cancellable, isFalse);
    expect(_order('0', status: OrderStatus.cancelled).cancellable, isFalse);
  });

  test("that the buyer's own order is done is said in words of its own", () async {
    final server = OrderDepositServer();
    final en = AppLocalizationsEn();
    for (final (details, words) in [('buyer_done', en.orderCancelBuyerDone), (null, en.orderStateRefused)]) {
      server.answers['cancel_customer_order_v1'] = (_) => refusal(DkCode.dkq03, details: details);
      await expectLater(
        SupabaseCustomerOrderRepository(server.client).cancel('ws-1', 'o1', reason: 'No good ones left'),
        throwsA(
          isA<OrderRefusal>().having(
            (r) => orderRefusalText(en, r, format: const AppFormat(locale: 'en', currencyCode: 'EUR')),
            'the words',
            words,
          ),
        ),
      );
    }
  });

  // no feed tells another device of a movement: it reads everything of the map again when it comes back to the app
  test('a return writes a movement only: the order, its deliveries and the movement are in what is read again for it', () {
    final read = {
      for (final c in [...moneyInvalidations, ...stockInvalidations])
        if (c.tables.contains('stock_movements')) ...c.providers,
    };
    expect(read, containsAll([customerOrderProvider, customerOrderPagesProvider, orderBacklogProvider, goodsDeliveriesProvider, stockReversibleProvider]));
  });
}
