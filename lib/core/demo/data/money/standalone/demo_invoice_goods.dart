// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4433 / #4718 -- the Demo's goods ledger as the invoices sell from it, and a goods line an invoice sells.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../demo_sold_parts.dart';
import '../demo_credit_returns.dart' show DemoCreditedGoods;

/// A goods line an invoice sells: its number on the invoice, the item and the exact quantity.
typedef DemoSoldLine = ({int n, String itemId, ExactQuantity quantity});

/// #4433 -- the Demo's goods ledger, as the invoices sell from it.
abstract interface class DemoInvoiceGoods {
  /// Whether [itemId] is an item the ledger keeps.
  bool sells(String itemId);

  /// The unit [itemId] is kept in; null for an item the ledger does not keep.
  String? unitOf(String itemId);

  /// #4479 -- [quantity] counted in [unit] as the item's inventory unit, or null when no conversion is defined.
  ExactQuantity? inInventoryUnit(
    String itemId,
    String unit,
    ExactQuantity quantity,
  );

  /// The first line the main store cannot serve, with the refusal that names a short component, or null.
  DemoShortLine? shortLine(List<({String itemId, ExactQuantity quantity})> lines);

  /// Moves the goods of an issued invoice out of the main store, linked to it, and answers the track IDs each line
  /// took (by the line's number on the invoice): the lots it was taken from, as received. A line that took nothing
  /// traced has none.
  Future<Map<int, List<LineTrack>>> sellOnInvoice(
    String invoiceId,
    List<DemoSoldLine> lines,
  );

  /// #4623 -- a delivery from an order takes its goods out of the main store, linked to [deliveryId].
  Future<void> sellOnDelivery(
    String deliveryId,
    List<({String itemId, ExactQuantity quantity})> lines,
  );

  /// #4558 -- the goods a credit note gives back return from the customer to the main store, linked to [creditId].
  /// [to] is the place they go to instead, [soldOn] the invoice that sold them: each part of what it took comes back.
  Future<void> returnOnCredit(
    String creditId,
    List<DemoCreditedGoods> lines, {
    String? to,
    String? soldOn,
  });

  /// The name of the place goods are sold from.
  String get soldFrom;

  /// Whether goods may be put in place [placeId]: one of the business's own, in use.
  bool takesGoods(String? placeId);
}
