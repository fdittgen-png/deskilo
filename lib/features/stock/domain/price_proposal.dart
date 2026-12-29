// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The price a group proposes for an item: what the item costs, the margin on that cost, the VAT a customer pays with it, and
// the rounding. Counted in whole numbers without limit, so that no cent is lost on the way.

/// What an item costs: [minor] is the price of a pack that holds num / den of the unit its stock is counted in. One unit may
/// so cost a part of a cent, which is kept until the price is worked out.
typedef ItemCost = ({int minor, int num, int den});

/// The highest amount that is still exact on every platform the app runs on.
final _most = BigInt.from(9007199254740991);

/// [n] / [d] as a whole number, half up.
BigInt _halfUp(BigInt n, BigInt d) => (n * BigInt.two + d) ~/ (d * BigInt.two);

/// What [net] costs a business that gets no VAT back: with [vatPercent] on it, rounded to the cent as an invoice says it. Null
/// while the rate is not known, because the price before VAT is then less than what is paid.
ItemCost? costWithVat(ItemCost net, num? vatPercent) {
  if (vatPercent == null) return null;
  final paid = _halfUp(BigInt.from(net.minor) * BigInt.from(10000 + (vatPercent * 100).round()), BigInt.from(10000));
  return paid > _most ? null : (minor: paid.toInt(), num: net.num, den: net.den);
}

/// What one unit costs in minor units, for a person to read; null where that is too large to say.
int? unitCostMinor(ItemCost cost) {
  final one = _halfUp(BigInt.from(cost.minor) * BigInt.from(cost.den), BigInt.from(cost.num));
  return one > _most ? null : one.toInt();
}

/// The amount [rounding] names in minor units of a currency with [minorPerMajor]: the step prices are rounded to, or for
/// `0.99` what they end in. Null where nothing is rounded, and in a currency that has no such amount.
int? priceRoundingMinor(String? rounding, int minorPerMajor) {
  final hundredths = int.tryParse(RegExp(r'^0\.([0-9]{2})$').firstMatch(rounding ?? '')?.group(1) ?? '');
  if (hundredths == null || hundredths == 0 || hundredths * minorPerMajor % 100 != 0) return null;
  return hundredths * minorPerMajor ~/ 100;
}

/// Whether [rounding] names what a price ends in, and not a step.
bool priceRoundingIsEnding(String? rounding) => rounding == '0.99';

/// The price of one unit in minor units: [cost] with [marginBps] on it and [vatPercent] VAT, rounded as [rounding] says. It is
/// rounded up, so that a price never earns less than the margin asked for. Null for a cost of nothing, because a margin on
/// nothing proposes no price, and for an amount that is too large.
int? proposedPriceMinor({required ItemCost cost, required int marginBps, required num vatPercent, required String? rounding, required int minorPerMajor}) {
  if (cost.minor <= 0) return null;
  final whole = BigInt.from(10000);
  final exact = BigInt.from(cost.minor) * BigInt.from(cost.den) * BigInt.from(10000 + marginBps) * BigInt.from(10000 + (vatPercent * 100).round());
  // to the cent first: a price that is on a step but for a part of a cent does not jump to the next one
  final cents = _halfUp(exact, BigInt.from(cost.num) * whole * whole);
  final named = priceRoundingMinor(rounding, minorPerMajor);
  final BigInt price;
  if (named == null) {
    price = cents;
  } else if (priceRoundingIsEnding(rounding)) {
    price = cents + (BigInt.from(named) - cents) % BigInt.from(minorPerMajor);
  } else {
    price = cents + (-cents) % BigInt.from(named);
  }
  return price > _most ? null : price.toInt();
}
