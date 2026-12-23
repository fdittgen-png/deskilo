// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where an invoice asks for a line's configured price. The server's reader answers the writers of quotations and orders
// only; in a business with neither, the line takes the catalogue's own price, read in the app, and says "list price".
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/format/amount_input.dart';
import '../domain/line_price.dart';
import 'item_variants_provider.dart';
import 'line_price_provider.dart';
import 'money_providers.dart' show invoicingBusinessProvider;
import 'pickable_units_provider.dart' show itemUnitPriceProvider;
import 'standalone_invoice_providers.dart' show invoiceServicesProvider;

/// The reader of an invoice line's price: the server's where it answers this business, else the catalogue's.
final invoiceLinePriceReaderProvider = Provider<LinePriceReader>((ref) {
  final keys = ref.watch(enabledFeatureKeysProvider);
  final answered = featureOn(keys, 'customerQuotes', byDefault: false) || featureOn(keys, 'salesOrders', byDefault: false);
  return answered ? ref.watch(linePriceReaderProvider) : _CataloguePriceReader(ref);
});

/// The price the catalogue itself states for an item, one of its variants, or a service, with the tax in it.
class _CataloguePriceReader implements LinePriceReader {
  const _CataloguePriceReader(this._ref);

  final Ref _ref;

  @override
  Future<ConfiguredLinePrice> linePrice(String workspaceId, LinePriceQuestion question) async {
    final cents =
        await _variantCents(workspaceId, question) ??
        await _ref.read(itemUnitPriceProvider((workspaceId: workspaceId, itemId: question.itemId, unit: question.unit)).future) ??
        await _serviceCents(workspaceId, question.itemId);
    if (cents == null) return const ConfiguredLinePrice(price: LinePrice.none);
    final text = amountInputText(cents, currency: _ref.read(invoicingBusinessProvider).currency, locale: 'en');
    return ConfiguredLinePrice(unitPrice: text, price: LinePrice(LinePriceSource.list, listUnitPrice: text));
  }

  /// The own price of the variant asked for; null for none.
  Future<int?> _variantCents(String workspaceId, LinePriceQuestion question) async {
    final id = question.variantId;
    if (id == null) return null;
    final variants = await _ref.read(itemVariantsProvider((workspaceId: workspaceId, itemId: question.itemId)).future);
    return variants.where((v) => v.id == id).firstOrNull?.priceCents;
  }

  /// The price of the service [id] of the catalogue; null when it is no service.
  Future<int?> _serviceCents(String workspaceId, String id) async {
    final services = await _ref.read(invoiceServicesProvider(workspaceId).future);
    return services.where((s) => s.id == id).firstOrNull?.priceCents;
  }
}
