// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a quantity of an order line comes to, before VAT and with it: the one reckoning of the app, rounded as the server's
// purchase_order_line_amounts and a line of an invoice round.
//
// Pure Dart: no Flutter, no l10n.
library;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show vatSplit;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'purchase_match.dart';

/// An amount before VAT and the same amount with it, in minor units.
typedef LineAmounts = ({int netCents, int grossCents});

/// A VAT percent is reckoned with in millionths of a percent: more digits than a rate has.
const int _percentScale = 1000000;

/// What [quantity] at [unitPriceCents] comes to under the VAT of [percent], none where it is null. The price is one before VAT;
/// with [priceGross] it has the VAT in it, and the VAT leaves the amount, not the price of one.
LineAmounts purchaseLineAmounts({
  required ExactQuantity quantity,
  required int unitPriceCents,
  double? percent,
  bool priceGross = false,
}) {
  final amount = acceptedGoodsCents([(accepted: quantity, unitPriceCents: unitPriceCents)]);
  return lineAmountsFrom(amount, percent: percent, gross: priceGross);
}

/// Both amounts of a line from the one its price makes, [amount]: with VAT where the price has it ([gross]), else before VAT.
LineAmounts lineAmountsFrom(int amount, {required double? percent, required bool gross}) =>
    gross ? (netCents: vatSplit(amount, percent ?? 0).netCents, grossCents: amount) : (netCents: amount, grossCents: amount + _vatOn(amount, percent));

/// The VAT of [percent] on [netCents], half away from zero; 0 without a percent.
int _vatOn(int netCents, double? percent) => roundedHalfUp(
  BigInt.from(netCents) * BigInt.from(((percent ?? 0) * _percentScale).round()),
  BigInt.from(100 * _percentScale),
);
