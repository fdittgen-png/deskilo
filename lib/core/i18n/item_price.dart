// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price of an item in words. A person who reads 0.00 in a list cannot tell whether somebody forgot the price or the
// item costs nothing, so a price of 0 is said. A document (an invoice, a quote, a receipt) shows the amount.
import '../../l10n/app_localizations.dart';

/// What an item of the catalogue costs, as a list, a choice or the page of the item says it.
abstract final class ItemPrice {
  /// The price [cents] as [amount] writes it, "Free of charge" for 0, and null for an item that is not [sold].
  static String? words(AppLocalizations l10n, int cents, String Function(int cents) amount, {bool sold = true}) => !sold
      ? null
      : cents == 0
      ? l10n.itemPriceFree
      : amount(cents);

  /// The same for a column, which says "Not sold" where it would be empty.
  static String cell(AppLocalizations l10n, int cents, String Function(int cents) amount, {bool sold = true}) =>
      words(l10n, cents, amount, sold: sold) ?? l10n.itemPriceNotSold;
}
