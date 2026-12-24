// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the editors of a quote, an order and an invoice ask for a line's configured price: always the server, which
// knows what is agreed with the customer.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../data/supabase_line_price_reader.dart';
import '../domain/line_price.dart';
import '../domain/line_variant.dart';
import 'credit_providers.dart';
import 'item_variants_provider.dart';

/// The reader of configured line prices, on the open business's own host.
final linePriceReaderProvider = Provider<LinePriceReader>(
  (ref) => SupabaseLinePriceReader(ref.watch(moneyClientProvider)),
);

/// The reader of the lines of a quote or an order: the server's, but no price while a variant is still to be chosen
/// among variants with prices of their own. The save would not keep the item's price either.
final draftLinePriceReaderProvider = Provider<LinePriceReader>(
  (ref) => _OpenVariantReader(ref, ref.watch(linePriceReaderProvider)),
);

/// Asks [_server] for a line's price unless its price waits for the choice of a variant.
class _OpenVariantReader implements LinePriceReader {
  const _OpenVariantReader(this._ref, this._server);

  final Ref _ref;
  final LinePriceReader _server;

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async =>
      question.variantId == null && await _variantsPriced(workspaceId, question.itemId)
      ? const ConfiguredLinePrice(price: LinePrice.none)
      : await _server.linePrice(workspaceId, question);

  /// Whether a variant of [itemId] has a price of its own. Variants that cannot be read keep no price away: the server
  /// decides again when the draft is saved.
  Future<bool> _variantsPriced(String workspaceId, String itemId) async {
    final List<LineVariant> variants;
    try {
      variants = await _ref.read(itemVariantsProvider((workspaceId: workspaceId, itemId: itemId)).future);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the variants of an item could not be read', error: e, stackTrace: st);
      return false;
    }
    return variants.any((v) => v.priceCents != null);
  }
}
