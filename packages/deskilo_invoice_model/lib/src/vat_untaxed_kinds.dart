// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a sale without VAT is to a return that asks for goods, services and work on buildings in boxes of their own. The
// twin of vat_return_states_apart and vat_return_untaxed_category on the server: both sides cut a document's amount after
// the money is spread over its rates, so the parts of a rate always come to what they came to uncut.
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';

import 'invoice.dart';
import 'invoice_line_commercial.dart';
import 'place_of_supply.dart' show uncl5305ReverseCharge;
import 'vat_goods_tax_point.dart';

/// Whether the return of [country] asks apart for what is sold without VAT: the Modelo 303 has a box for exported goods, one
/// for what is sold inside the Union, one for what is not subject by the rules of location, and one for the reverse charge
/// at home. The form of every other country reads the categories as the documents have them.
bool vatReturnStatesApart(String country) => country.trim().toUpperCase() == 'ES';

/// The category in which such a return states [line], sold without VAT to a customer in [buyerCountry]; '' for a line that has
/// none of its own. The causes are those of the libro and the SII (`esOperationOf`):
///   * work on a building abroad is not subject by the rules of location. The instructions of the form name no buildings for
///     box 120; it is read from their "any other supply not subject by the rules of location".
///   * goods that leave the Union are an export, services for a customer there are not subject by those rules.
///   * a reverse charge to a customer at home is owed by that customer, one across a border is a sale inside the Union. Goods
///     without a country of the customer count as sold at home: nothing says that they left.
String vatUntaxedCategory(InvoiceLine line, String buyerCountry) {
  if (line.isWorkAbroad) return 'O';
  final buyer = buyerCountry.trim().toUpperCase();
  return switch (line.vatCategory) {
    'G' when line.sellsGoods => vatExportCategory,
    uncl5305ReverseCharge when buyer == 'ES' || (buyer.isEmpty && line.sellsGoods) => vatDomesticReverseCategory,
    final category => category,
  };
}

/// The untaxed part of one group of a document, cut into the categories of [vatUntaxedCategory] while the money comes in.
class VatUntaxedKinds {
  /// The categories with their gross and net amounts, in the order of their names as the server has them.
  VatUntaxedKinds._(this._amounts) : _stated = {for (final c in _amounts.keys) c: (0, 0)};

  final Map<String, (int, int)> _amounts;

  /// What [take] has stated so far of each category.
  final Map<String, (int, int)> _stated;

  /// The kinds of the untaxed lines of [invoice], those of work abroad or the others; null for a [percent] that is taxed, where
  /// the return of [returnCountry] asks for nothing apart, or where the goods of the invoice fall due by themselves (a document frozen
  /// under the rule of another country).
  static VatUntaxedKinds? of(Invoice invoice, String returnCountry, {required double percent, required bool abroad}) {
    if (percent != 0) return null;
    if (!vatReturnStatesApart(returnCountry) || invoice.legalSnapshot?[goodsExigibilityKey] == 'delivery') return null;
    final frozen = invoice.vatTotals.where((t) => t.percent == 0).firstOrNull?.category ?? '';
    final sums = <String, (int, int)>{};
    for (final line in invoice.lines.where((l) => l.vatPercent == 0 && l.isWorkAbroad == abroad)) {
      final own = vatUntaxedCategory(line, invoice.buyerParty?.country ?? '');
      final category = own.isEmpty ? frozen : own;
      final (gross, net) = sums[category] ?? (0, 0);
      sums[category] = (gross + line.amountCents, net + line.authoritativeNetCents);
    }
    if (sums.isEmpty) return null;
    return VatUntaxedKinds._({for (final c in sums.keys.toList()..sort()) c: sums[c]!});
  }

  /// What each category adds when the group has come to [target] in all, with [received] of [magnitude] paid or due; the whole
  /// group once it is [complete]. The rounding goes to the widest category.
  List<({String category, int gross, int net})> take(
    int target, {
    required int received,
    required int magnitude,
    required bool complete,
  }) {
    final reached = {..._amounts};
    if (!complete) {
      var placed = 0;
      for (final MapEntry(key: c, value: (gross, _)) in _amounts.entries) {
        final cents = (gross * received / magnitude).round();
        reached[c] = (cents, cents);
        placed += cents;
      }
      final widest = _amounts.keys.reduce((a, b) => _amounts[a]!.$1.abs() >= _amounts[b]!.$1.abs() ? a : b);
      final cents = reached[widest]!.$1 + target - placed;
      reached[widest] = (cents, cents);
    }
    final added = <({String category, int gross, int net})>[];
    for (final MapEntry(key: c, value: (gross, net)) in reached.entries) {
      final (before, netBefore) = _stated[c]!;
      added.add((category: c, gross: gross - before, net: net - netBefore));
      _stated[c] = (gross, net);
    }
    return added;
  }
}
