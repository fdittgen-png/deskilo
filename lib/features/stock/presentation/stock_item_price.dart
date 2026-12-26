// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of an item of the stock and the VAT inside it, as the list, the card and the item's page say it: a price a
// customer pays, so a business that charges VAT reads "Price incl. VAT" and the rate; any other business reads "Price".
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate, VatRegime, vatRegimeFromWire;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/item_price.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/item_offer.dart';
import '../../money/domain/service_item.dart';
import '../../money/presentation/vat_price_label.dart';
import '../../money/providers/money_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/stock_registry.dart';

/// What the stock's pages need to say a price with its VAT: whether the business charges any, its rates, and the services
/// the items are, which carry each item's rate.
class StockItemPrices {
  const StockItemPrices({required this.chargesVat, required this.rates, required this.services});

  /// The prices of the current business; a page that asks is drawn again when a rate or a service changes.
  factory StockItemPrices.watch(WidgetRef ref) => StockItemPrices(
    chargesVat: vatRegimeFromWire(ref.watch(currentWorkspaceProvider).value?.vatRegime) == VatRegime.vatRegistered,
    rates: ref.watch(vatRatesProvider).value ?? const [], // empty-ok: an unread rate names no VAT, never a wrong one
    services: {for (final s in ref.watch(allServicesProvider).value ?? const <ServiceItem>[]) s.id: s}, // empty-ok: as above
  );

  final bool chargesVat;
  final List<VatRate> rates;

  /// The business's services by id.
  final Map<String, ServiceItem> services;

  /// What the price is called: with its VAT where the business charges any.
  String label(AppLocalizations l10n) => chargesVat ? l10n.stockItemFormPriceVat : l10n.servicesPrice;

  /// The VAT rate of the item of [row], its own or else the business's standard one ("20 %"); null where none is charged
  /// or the rate could not be read.
  String? vat(BuildContext context, StockRegistryRow row) {
    final service = services[row.itemId];
    if (!chargesVat || service == null) return null;
    final own = service.vatRateId;
    final rate = rates.where((r) => own.isEmpty ? r.isDefault && r.active : r.id == own).firstOrNull;
    return rate == null ? null : appFormatOf(context).ratePercent(rate.percent);
  }

  /// Whether the item of [row] is sold; one whose service could not be read is taken as sold.
  bool sold(StockRegistryRow row) => switch (services[row.itemId]) {
    final service? => ItemOffer.isSold(service),
    null => true,
  };

  /// Whether [row] is offered for nothing: active, sold, and somebody entered 0 as its price.
  bool free(StockRegistryRow row) => switch (services[row.itemId]) {
    final service? => ItemOffer.sells(service) && row.priceCents == 0,
    null => false,
  };

  /// The price of [row] alone, or [cents] where the page knows a newer one; that there is none in words, never a zero
  /// nobody entered.
  String price(BuildContext context, StockRegistryRow row, {int? cents}) => switch (cents ?? row.priceCents) {
    final cents? => ItemPrice.cell(context.l10n, cents, appFormatOf(context).money, sold: sold(row)),
    null => sold(row) ? context.l10n.stockItemAttentionNoPrice : context.l10n.itemPriceNotSold,
  };

  /// The price of [row] with its VAT in one line, for a card; null without a price and for an item that is not sold.
  String? sentence(BuildContext context, StockRegistryRow row) {
    final cents = row.priceCents;
    if (cents == null || !sold(row)) return null;
    if (cents == 0) return context.l10n.itemPriceFree;
    final format = appFormatOf(context);
    final service = services[row.itemId];
    return grossPriceText(
      context.l10n,
      format.money(cents),
      chargesVat: chargesVat,
      // an item whose service could not be read has no rate to name
      rates: service == null ? const [] : rates,
      vatRateId: service?.vatRateId ?? '',
      format: format,
    );
  }
}
