// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was agreed on an order and is to be remembered for its supplier: kept from the moment the order is saved until it is sent,
// then written to the supplier's articles. The articles belong to the stock, which the composition root wires (the money feature
// never imports it); with nothing wired, or without the right to change them, nothing is offered.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ids/request_id.dart';
import '../../../core/trace/trace_logger.dart';

/// The price and the unit agreed for an item; a null [unit] leaves the unit of the article as it is.
typedef AgreedArticle = ({String supplierId, String itemId, String itemName, String? unit, int netPriceCents, String currency});

/// Writes an agreed article of a business, under a request id.
typedef SaveAgreedArticle = Future<void> Function(String workspaceId, AgreedArticle article, String requestId);

/// What the person said of an order's lines: the articles to remember, and the items they do not want remembered.
typedef OrderAgreement = ({List<AgreedArticle> articles, Set<String> declined});

/// Writes an agreed article; null where nothing is wired or the person may not.
final agreedArticleSaverProvider = Provider<SaveAgreedArticle?>((ref) => null);

/// The agreements of the saved orders that are not sent yet, by order id.
class AgreedArticles extends Notifier<Map<String, OrderAgreement>> {
  @override
  Map<String, OrderAgreement> build() => const {};

  /// Keeps [agreement] for the order [orderId] until it is sent; it replaces what was said before.
  void keep(String orderId, OrderAgreement agreement) => state = {...state, orderId: agreement};

  /// Writes what was agreed on [orderId], once, now that it is sent; answers the names of the items that could not be written.
  Future<List<String>> remember(String workspaceId, String orderId) async {
    final agreed = state[orderId];
    if (agreed == null) return const [];
    state = {...state}..remove(orderId);
    final save = ref.read(agreedArticleSaverProvider);
    final failed = <String>[];
    for (final article in agreed.articles) {
      try {
        if (save == null) throw StateError('nothing writes a supplier article here');
        await save(workspaceId, article, newRequestId());
      } on Object catch (e, st) {
        TraceLogger.instance.error('money', 'an agreed price was not written to the supplier article', error: e, stackTrace: st);
        failed.add(article.itemName);
      }
    }
    return failed;
  }
}

/// What was agreed on the orders still to be sent.
final agreedArticlesProvider = NotifierProvider<AgreedArticles, Map<String, OrderAgreement>>(AgreedArticles.new);

/// The order whose goods are already here: its page opens the form of the delivery once.
class OrderAlreadyHere extends Notifier<String?> {
  @override
  String? build() => null;

  /// The goods of [orderId] are here.
  void announce(String orderId) => state = orderId;

  /// Whether the delivery form of [orderId] is to be opened now; true once.
  bool take(String orderId) {
    if (state != orderId) return false;
    state = null;
    return true;
  }
}

/// The order whose delivery form is opened next; null for none.
final orderAlreadyHereProvider = NotifierProvider<OrderAlreadyHere, String?>(OrderAlreadyHere.new);
