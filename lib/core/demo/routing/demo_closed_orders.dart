// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;

import '../data/money/demo_credit_note_goods.dart' show DemoClosedOrders;
import '../demo_fixture.dart';
import '../demo_space_orders.dart' show demoCustomerOrders;
import '../demo_spaces.dart';

/// The closed sales orders of the business [_id] of a Demo session: a cancelled credit note opens one again, which its history
/// and the feed of the business tell.
class DemoClosedOrdersOfSpace implements DemoClosedOrders {
  const DemoClosedOrdersOfSpace(this._fixture, this._key, this._id);

  final DemoFixture _fixture;
  final DemoSpaceKey _key;
  final String _id;

  @override
  String? closedNumber(String orderId) => demoCustomerOrders(_fixture, _key).closedNumber(_id, orderId);

  @override
  Future<void> openAgain(String orderId, Invoice credit) async {
    final (:number, :reason) = await demoCustomerOrders(_fixture, _key).openAgain(_id, orderId, credit.number);
    _fixture.space(_key).events.recordOrderOpenAgain(
      _fixture.actor.memberId,
      credit: (id: credit.id, number: credit.number, totalCents: credit.totalCents),
      order: (id: orderId, number: number, reason: reason),
    );
  }
}
