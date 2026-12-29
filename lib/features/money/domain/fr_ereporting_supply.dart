// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the lines of one invoice are to the French sales report: goods, services or a deposit, each on its day.
//
// The category is the SUPPLY (goods or services) and the rate separately, from the facts frozen on a commercial line,
// never from the rate alone. A goods line and a service line at the same rate stay two lines of the report. Which line
// is goods, and on which day, is asked where the return asks it (`goodsDays`), so the two cannot part.
//
// A commercial line contributes its authoritative frozen net and tax, never a recomputation. Everything the engine
// cannot express yet is refused with a typed reason: no category is guessed, no payment is split in proportion, nothing
// is dropped.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import 'fr_ereporting_capacity.dart';

/// The transaction category of a taxed supply in the e-reporting flows:
/// TLB1 goods delivered and taxed in France, TPS1 services taxed in France, TNT1 services not taxed there.
const String _goodsCategory = 'TLB1';
const String _serviceCategory = 'TPS1';
const String _untaxedCategory = 'TNT1';

/// The category of a service at [percent].
String frServiceCategory(double percent) => percent > 0 ? _serviceCategory : _untaxedCategory;

/// The category of what the till sold at [percent].
String frTillCategory({required bool goods, required double percent}) => goods ? _goodsCategory : frServiceCategory(percent);

/// The lines of an invoice that are money and no supply.
const _moneyKinds = {'payment', 'expense'};

/// One day's sale of one supply category at one rate, from frozen amounts. A deposit has no category: none of the four
/// kinds of sale the specification lists is one.
typedef FrSupplySale = ({String category, double percent, DateTime on, int netCents, int vatCents});

/// What an invoice's lines say about its supply.
class FrSupply {
  /// Keeps what was read of the lines.
  const FrSupply({
    required this.hasGoods,
    required this.asksDeposit,
    required this.sales,
    required this.reasons,
    required this.moneyReasons,
  });

  /// Whether any line is goods.
  final bool hasGoods;

  /// Whether the invoice asks for a deposit, or credits one, that is reported as money.
  final bool asksDeposit;

  /// The amounts per category, rate and day.
  final List<FrSupplySale> sales;

  /// Why the invoice cannot be reported in any month.
  final List<FrUnresolvedReason> reasons;

  /// Why it cannot be reported in a month that has money for it: the payment data would be owed.
  final List<FrUnresolvedReason> moneyReasons;
}

/// Reads the lines of [invoice], issued on the day [issued], for the supply distinction. [kind] is how its buyer was
/// sorted, [onReceipts] whether the VAT of its services falls due with the money. Where it does not, the seller reports
/// no money for services, so a deposit for a service stays the sale its invoice states.
FrSupply frSupplyOf(Invoice invoice, FrBuyerKind kind, {required DateTime issued, required bool onReceipts}) {
  // by identity: two lines may say the same
  final goodsOn = Map<InvoiceLine, DateTime>.identity()
    ..addEntries([for (final g in invoice.goodsDays(issued)) MapEntry(g.line, g.on)]);
  final reasons = {
    for (final line in invoice.lines) ?_refusalOf(line, goods: goodsOn.containsKey(line)),
  };
  final moneyReasons = {
    for (final line in invoice.lines)
      if (!goodsOn.containsKey(line) && _taxIsNotItsRate(line)) FrUnresolvedReason.amountRuleUnsupported,
  };
  bool asked(InvoiceLine line) => line.asksDeposit && (onReceipts || line.sellsGoods);
  final read = [
    for (final line in invoice.lines)
      if (_isSupply(line)) line,
  ];
  final sums = _sumsOf([
    for (final line in read)
      // A private person's deposit is money received and no sale; to a business abroad it is an invoice like any other.
      if (!asked(line) || kind != FrBuyerKind.b2c) (line: line, deposit: asked(line), goodsDay: goodsOn[line]),
  ], issued: issued);
  final services = read.any((line) => !asked(line) && !goodsOn.containsKey(line));
  if (goodsOn.isNotEmpty && kind == FrBuyerKind.b2bInternational) {
    // A delivery to a business abroad is an intra-EU or export treatment the
    // engine does not express.
    reasons.add(FrUnresolvedReason.goodsAbroadUnsupported);
  }
  if (goodsOn.isNotEmpty && services) {
    // The split of a receipt between goods and services needs a confirmed
    // line allocation or a reviewed rule; neither exists yet.
    moneyReasons.add(FrUnresolvedReason.missingReceiptAllocation);
  }
  final settled = invoice.lines.any((l) => l.takesBack);
  return FrSupply(
    hasGoods: goodsOn.isNotEmpty,
    asksDeposit: read.any(asked),
    sales: [
      for (final MapEntry(key: (category, percent, on), value: sum) in sums.entries)
        // what the deposits have paid whole states nothing more
        if (!settled || sum.net != 0 || sum.vat != 0)
          (category: category, percent: percent, on: on, netCents: sum.net, vatCents: sum.vat),
    ],
    reasons: reasons.toList(),
    moneyReasons: moneyReasons.toList(),
  );
}

/// The frozen amounts of [lines] added up by category, rate and day: goods on their day, everything else on the day the
/// invoice was [issued].
Map<(String, double, DateTime), ({int net, int vat})> _sumsOf(
  List<({InvoiceLine line, bool deposit, DateTime? goodsDay})> lines, {
  required DateTime issued,
}) {
  final sums = <(String, double, DateTime), ({int net, int vat})>{};
  for (final (:line, :deposit, :goodsDay) in lines) {
    final category = switch (goodsDay) {
      _ when deposit => '',
      null => frServiceCategory(line.vatPercent),
      _ => _goodsCategory,
    };
    final key = (category, line.vatPercent, goodsDay ?? issued);
    final net = line.authoritativeNetCents;
    final seen = sums[key];
    sums[key] = (
      net: (seen?.net ?? 0) + net,
      vat: (seen?.vat ?? 0) + (line.exactFacts?.amounts.taxMinor ?? line.amountCents - net),
    );
  }
  return sums;
}

/// Whether [line] states a supply this reader can count: not one of another version, and no money taken off a bill.
bool _isSupply(InvoiceLine line) =>
    line.unsupportedFacts == null && (line.exactFacts != null || !_moneyKinds.contains(line.kind));

/// Why [line], which is [goods] or not, cannot be reported; null when it can.
FrUnresolvedReason? _refusalOf(InvoiceLine line, {required bool goods}) {
  if (line.unsupportedFacts != null) return FrUnresolvedReason.unsupportedCommercialLine;
  // Goods sent abroad without VAT, whoever buys them, are no sale taxed in France: the invoice froze why they are free.
  if (line.goodsFreeOfVat != null) return FrUnresolvedReason.goodsAbroadUnsupported;
  // A zero rate alone proves neither an exemption nor an out-of-scope
  // supply: no category is inferred.
  return goods && line.vatPercent <= 0 ? FrUnresolvedReason.goodsZeroRateUnsupported : null;
}

/// Whether the frozen tax of [line] is not what its rate says: the payment data, derived from the rate, would disagree
/// with the invoice.
bool _taxIsNotItsRate(InvoiceLine line) => switch (line.exactFacts) {
  null => false,
  final facts => facts.amounts.taxMinor != vatSplit(line.amountCents, line.vatPercent).vatCents,
};
