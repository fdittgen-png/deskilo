// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the sheet that invoices a quote or an order says about goods that cross a border: the answer of that document.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/state/settled_value.dart';
import '../../domain/customer_order.dart';
import '../../domain/goods_abroad.dart';
import '../../providers/customer_order_providers.dart';
import '../../providers/customer_quote_providers.dart';

/// The document an invoice is made from, and what is said of its goods; the answer is watched, so it follows what a person
/// supplies while the sheet is open.
typedef InvoicedGoods = ({GoodsDocument document, GoodsAbroad? Function(WidgetRef ref) answer});

/// The goods of the order [orderId] of the customer [subjectId], as its revision in force says them.
InvoicedGoods goodsOfOrder({required String workspaceId, required String orderId, required String subjectId}) => (
  document: (workspaceId: workspaceId, subjectId: subjectId, isOrder: true, id: orderId),
  answer: (ref) =>
      ref.watch(customerOrderProvider((workspaceId: workspaceId, orderId: orderId))).settled?.current?.goodsAbroad,
);

/// The goods of the quote [quoteId] of the customer [subjectId], as the revision that was answered says them, else the latest.
InvoicedGoods goodsOfQuote({required String workspaceId, required String quoteId, required String subjectId}) => (
  document: (workspaceId: workspaceId, subjectId: subjectId, isOrder: false, id: quoteId),
  answer: (ref) {
    final quote = ref.watch(customerQuoteProvider((workspaceId: workspaceId, quoteId: quoteId))).settled;
    final decided = quote?.revisions.where((r) => r.revision == quote.decision?.revision).firstOrNull;
    return (decided ?? quote?.revisions.lastOrNull)?.goodsAbroad;
  },
);
