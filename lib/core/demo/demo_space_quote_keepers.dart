// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands from an accepted quote outside the quotes, the orders and the invoices of a Demo space: goods handed over, a
// service that was opened, the order of the linked business.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import 'data/money/demo_goods_delivery.dart';
import 'data/quotes/demo_quote_set_aside.dart';
import 'data/quotes/demo_quotes_domain.dart';
import 'demo_fixture.dart';
import 'demo_space_fulfilments.dart';
import 'demo_spaces.dart';
import 'seed/demo_counterpart_documents.dart';
import 'seed/demo_counterpart_seed.dart' show demoCounterparts;

/// The refusal that names what of these stands from the quote [quoteId] of [key]'s space, in the server's order; null when
/// nothing does.
Future<QuoteRefusal?> demoQuoteKeptElsewhere(DemoFixture fixture, DemoSpaceKey key, String quoteId) async {
  final money = fixture.space(key).money;
  final shipped = demoGoodsDeliveryOf(money, () => null, money.clock).shippedOf({quoteId});
  for (final (:delivery, back: _) in shipped) {
    // goods that all came back to be sent again count as not delivered
    final out = delivery.lines.entries.any((l) => (delivery.again[l.key] ?? ExactQuantity.zero) < l.value);
    if (out) return demoQuoteKept(QuoteKeptBy.delivery, delivery.id);
  }
  final service = await demoServiceFulfilments(fixture, key).openFromQuote(quoteId);
  if (service != null) return demoQuoteKept(QuoteKeptBy.service, service);
  final shared = demoCounterparts(fixture);
  return switch ((shared.fromQuote(quoteId), shared.documents)) {
    (final row?, final DemoSharedDocuments documents) when documents.buyerHoldsOrder(row) =>
      demoQuoteKept(QuoteKeptBy.partnerOrder),
    _ => null,
  };
}
