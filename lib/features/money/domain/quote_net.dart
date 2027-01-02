// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a line of a working draft comes to before VAT.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show parseCommercialDecimal;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;

import 'standalone_invoice.dart';

/// What [line] comes to as entered, in minor units of [currency]: its quantity times its unit price, shared out over the
/// quantity that price is for, worked out exactly and rounded once, halves away from zero, as the issuer rounds a line. A
/// price given with VAT included counts as entered. Null while a part is missing or is no number.
int? quoteLineNetMinor(StandaloneLine line, String currency) {
  final quantity = parseCommercialDecimal(line.quantity, positive: false).value?.value;
  final price = parseCommercialDecimal(line.unitPrice, positive: false).value?.value;
  final base = parseCommercialDecimal(line.baseQuantity).value?.value;
  if (quantity == null || price == null || base == null) return null;
  final minor = quantity.units * price.units * BigInt.from(10).pow(Currencies.minorDigits(currency)) * base.denominator;
  final shared = quantity.denominator * price.denominator * base.units;
  final whole = (minor.abs() * BigInt.two + shared) ~/ (shared * BigInt.two);
  return (minor.isNegative ? -whole : whole).toInt();
}
