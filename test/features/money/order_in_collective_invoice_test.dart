// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order whose invoice was taken into a collective invoice: what the server says of it is read and said, the page leads to the
// collective invoice, and whoever may not open that one gets no dead link.
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/presentation/orders/order_collective_card.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

/// The payment of an order as the server answers it, in the state [state] with [collective].
OrderPayment _payment(String state, Map<String, Object?>? collective) => OrderPayment.fromJson(
  JsonReader.of({'state': state, 'invoice_id': 'i1', 'paid_minor': 0, 'open_minor': 10000, 'collective': collective}, context: 'payment'),
);

void main() {
  test('the collective invoice is read, and a part payment is not divided', () {
    final partly = _payment('partly', {'invoice_id': 's1', 'number': 'INV-3', 'divided': false});
    expect(partly.collective?.invoiceId, 's1');
    expect(partly.collective?.number, 'INV-3');
    expect(partly.amountsKnown, isFalse, reason: 'what is left of this order is unknown');
    expect(_payment('unpaid', null).collective, isNull);
    expect(_payment('unpaid', null).amountsKnown, isTrue);
  });

  test('a payment for such an order is refused with the way to the collective invoice', () {
    final l10n = AppLocalizationsEn();
    expect(
      orderRefusalText(l10n, const OrderRefusal(OrderRefusalKind.collected, missing: ['INV-3'])),
      'The invoice of this order is in collective invoice INV-3. Record the payment there.',
    );
  });

  testWidgets('the page names the collective invoice and offers to open it', (tester) async {
    await pumpApp(tester, OrderCollectiveCard(payment: _payment('unpaid', {'invoice_id': 's1', 'number': 'INV-3', 'divided': true})));
    expect(find.textContaining('collective invoice INV-3'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-collective-open')), findsOneWidget);
  });

  testWidgets('whoever may not open it reads that there is one, without a link', (tester) async {
    await pumpApp(tester, OrderCollectiveCard(payment: _payment('paid', {'invoice_id': null, 'number': null, 'divided': true})));
    expect(find.textContaining('in a collective invoice'), findsOneWidget);
    expect(find.byKey(const ValueKey('order-collective-open')), findsNothing);
  });
}
