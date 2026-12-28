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

/// The category in which a return with [names] of its own states [line], sold without VAT by a business in [seller] to a customer in
/// [buyer], both ISO codes in capitals; '' for a line that has none of its own:
///   * work on a building abroad is not subject by the rules of location, in every country.
///   * a reverse charge to a customer at home is owed by that customer, one across a border is a sale inside the Union. Goods
///     without a country of the customer count as sold at home: nothing says that they left.
///   * in Spain the names are the causes of the libro and the SII (`esOperationOf`).
String _untaxedCategory(InvoiceLine line, VatUntaxedKindNames names, {required String seller, required String buyer}) {
  if (line.isWorkAbroad) return 'O';
  final own = switch (line.vatCategory) {
    'G' => line.sellsGoods ? names.goodsOut : names.serviceOut,
    uncl5305ReverseCharge when buyer == seller || (buyer.isEmpty && line.sellsGoods) => names.atHome,
    uncl5305ReverseCharge when line.sellsGoods => names.goodsUnion,
    'Z' => names.zero,
    _ => null,
  };
  return own ?? line.vatCategory;
}

/// The untaxed part of one group of a document, cut into the categories of [_untaxedCategory] while the money comes in.
class VatUntaxedKinds {
  /// The categories with their gross and net amounts, in the order of their names as the server has them.
  VatUntaxedKinds._(this._amounts) : _stated = {for (final c in _amounts.keys) c: (0, 0)};

  final Map<String, (int, int)> _amounts;

  /// What [take] has stated so far of each category.
  final Map<String, (int, int)> _stated;

  /// What the return of [returnCountry] calls an untaxed line of [invoice], '' for a taxed one; null where it asks for nothing apart.
  static String Function(InvoiceLine line)? categoryOf(Invoice invoice, String returnCountry) {
    final seller = returnCountry.trim().toUpperCase();
    final names = vatUntaxedKindNamesOf(seller);
    if (names == null) return null;
    final frozen = invoice.vatTotals.where((t) => t.percent == 0).firstOrNull?.category ?? '';
    final buyer = (invoice.buyerParty?.country ?? '').trim().toUpperCase();
    return (line) {
      if (line.vatPercent != 0) return '';
      final own = _untaxedCategory(line, names, seller: seller, buyer: buyer);
      return own.isEmpty ? frozen : own;
    };
  }

  /// The kinds of the untaxed lines of [invoice], those of work abroad or the others, that wait for the money: the goods in
  /// [delivered] fell due by themselves. Null for a [percent] that is taxed and where the return of [returnCountry] asks for nothing apart.
  static VatUntaxedKinds? of(
    Invoice invoice,
    String returnCountry, {
    required double percent,
    required bool abroad,
    Iterable<GoodsDue> delivered = const [],
  }) {
    if (percent != 0) return null;
    final categoryOf = VatUntaxedKinds.categoryOf(invoice, returnCountry);
    if (categoryOf == null) return null;
    final sums = <String, (int, int)>{};
    void add(String category, int gross, int net) {
      final (grossBefore, netBefore) = sums[category] ?? (0, 0);
      sums[category] = (grossBefore + gross, netBefore + net);
    }

    for (final line in invoice.lines.where((l) => l.vatPercent == 0 && l.isWorkAbroad == abroad)) {
      add(categoryOf(line), line.amountCents, line.authoritativeNetCents);
    }
    // materials of work abroad are never among them
    if (!abroad) {
      for (final due in delivered.where((d) => d.percent == 0)) {
        add(due.kind, -due.grossCents, -due.netCents);
      }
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
