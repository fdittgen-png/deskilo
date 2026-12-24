// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4510 (FIN-05) -- the services of the business's catalogue a quote or an invoice line may be picked from. Picking one fills the
// line in (its name, its price, its VAT rate, what it supplies) and keeps its identity on the line; what the line holds is
// what was agreed, so a later edit of the catalogue changes no saved line.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'item_promotion.dart';
import 'standalone_invoice.dart' show lineUnitDay, lineUnitHour, lineUnitPiece;

/// One service of the catalogue, as a line offers it.
class InvoiceService {
  const InvoiceService({
    required this.id,
    required this.name,
    required this.priceCents,
    this.vatRateId,
    this.supply = 'property',
    this.promotion = ItemPromotion.none,
    this.saleUnit,
    this.durationMinutes,
  });

  factory InvoiceService.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'services');
    return InvoiceService(
      id: r.string('id'),
      name: r.stringOr('name'),
      priceCents: r.integer('price_cents'),
      vatRateId: r.stringOrNull('vat_rate_id'),
      supply: r.stringOr('supply_class', 'property') == 'general' ? 'general' : 'property',
      saleUnit: r.stringOrNull('default_sale_unit'),
      durationMinutes: r.intOrNull('duration_minutes'),
    );
  }

  final String id;
  final String name;

  /// The service's price, VAT-inclusive, in minor units.
  final int priceCents;

  /// The VAT rate the service is taxed at; null takes the business's default.
  final String? vatRateId;

  /// What the line supplies for the place of supply: `property` (connected with the premises) or `general`.
  final String supply;

  /// #4681 -- its promotional price and dates.
  final ItemPromotion promotion;

  /// The unit the business says the service is sold in; null when it says none.
  final String? saleUnit;

  /// How long one of the service lasts, in minutes; null when it has no length.
  final int? durationMinutes;

  /// The unit the price of the service is for: the one the business gave it, else the one its length amounts to, else a
  /// piece.
  String get soldIn {
    if (saleUnit case final unit? when unit.isNotEmpty) return unit;
    return switch (durationMinutes) {
      480 => lineUnitDay,
      60 => lineUnitHour,
      // no unit stands for another length, half a day included: its price is for the whole of it, never for one hour
      _ => lineUnitPiece,
    };
  }

  /// #4681 -- the service as a line picked on [day] (a business date) takes it: at its promotional price while
  /// [promotionsOn] and the promotion runs that day.
  InvoiceService on(DateTime day, {required bool promotionsOn}) => promotionsOn && promotion.runsOn(day)
      ? _priced(promotion.priceCents!, ItemPromotion.none)
      : this;

  /// The same service carrying [p], as its row is read.
  InvoiceService promoted(ItemPromotion p) => _priced(priceCents, p);

  /// The same service at the price [cents] under the promotion [p].
  InvoiceService _priced(int cents, ItemPromotion p) => InvoiceService(
    id: id,
    name: name,
    priceCents: cents,
    vatRateId: vatRateId,
    supply: supply,
    promotion: p,
    saleUnit: saleUnit,
    durationMinutes: durationMinutes,
  );
}

/// Reads the services a business has on offer that are not kept in stock.
abstract interface class InvoiceServiceCatalogue {
  Future<List<InvoiceService>> services(String workspaceId);
}
