// SPDX-License-Identifier: AGPL-3.0-or-later
import 'demo_orders_domain.dart';

/// Weighs [asked], what one side of a linked order wants, as the server does: against [first], the order as it was first
/// sent, and [own], the order of the side that answers. [matches] gives the purchase line of each line of the seller.
/// Null when only the day changes, which no limit is asked about.
WeighedChange? weighDemoChange({
  required CounterpartTerms first,
  required CounterpartTerms? own,
  required CounterpartTerms asked,
  required Map<String, String> matches,
  required LinkAutoLimit limit,
}) {
  final sent = _paired(first, asked, matches);
  final standing = own == null ? null : _paired(own, asked, matches);
  WeighedChange asks(LimitReason why, {String line = '', num from = 0, num to = 0, bool overAmount = false}) =>
      WeighedChange(limit: limit, asks: why, line: line, was: from, now: to, overAmount: overAmount);
  bool over(num a, num b) => limit.percentTenths != null && (b - a).abs() * 1000 > a * limit.percentTenths!;
  bool dear(num cents) => limit.cents != null && cents.abs() > limit.cents!;

  final (cost, costNow) = (_cost(first), _cost(asked));

  if (standing != null && standing.every(_sameLine)) return null;
  if (limit.isEmpty) return asks(LimitReason.noLimit);
  if (asked.currency != first.currency) return asks(LimitReason.currency);
  for (final pair in [...sent, ...?standing]) {
    if (_otherThing(pair) case (final why, final line)?) return asks(why, line: line);
  }
  // a total that its own lines do not give measures nothing
  if (cost != first.netCents || costNow != asked.netCents) return asks(LimitReason.unknown);
  final overPercent = over(cost, costNow);
  if (overPercent || dear(costNow - cost)) {
    return asks(LimitReason.total, from: cost, to: costNow, overAmount: !overPercent);
  }
  for (final (had, value) in sent) {
    if (had == null || value == null) continue;
    // each of the two in money too, so that a higher price is not made up for by a smaller quantity
    for (final (why, from, to, times) in [
      (LimitReason.price, had.unitPriceCents, value.unitPriceCents, had.quantity),
      (LimitReason.quantity, had.quantity, value.quantity, had.unitPriceCents),
      ..._withVat(had, value),
    ]) {
      final overPercent = over(from, to);
      if (overPercent || dear((to - from) * times)) {
        final [was, now] = why == LimitReason.price ? [from.round(), to.round()] : [from, to];
        return asks(why, line: value.description, from: was, to: now, overAmount: !overPercent);
      }
    }
  }
  return WeighedChange(limit: limit);
}

/// The price of a line that has the VAT in it, by itself as well: what the quantity first sent comes to before VAT at both prices
/// and, where both have the VAT in them, with it. Nothing for two prices before VAT.
Iterable<(LimitReason, num, num, num)> _withVat(CounterpartLine had, CounterpartLine value) sync* {
  final (was, now) = (had.priceWithVat, value.priceWithVat);
  if (was == null && now == null) return;
  final pieces = had.quantity == 0 ? 1 : had.quantity;
  yield (LimitReason.price, had.netCents / pieces, value.netCentsOf(had.quantity) / pieces, pieces);
  if (was != null && now != null) yield (LimitReason.price, was.cents, now.cents, had.quantity);
}

/// What the lines of [terms] cost together, each rounded to the cent.
int _cost(CounterpartTerms terms) => terms.lines.fold(0, (sum, l) => sum + l.netCents);

/// Whether two lines say the same thing in the same unit.
bool _sameThing(CounterpartLine a, CounterpartLine b) => a.description == b.description && a.unitCode == b.unitCode;

/// One line before and after; null where it came or went.
typedef _Pair = (CounterpartLine?, CounterpartLine?);

/// The lines of [was] and [now] side by side: by their id or by what [matches] says of them, and then by the same words,
/// since each side numbers its own lines.
List<_Pair> _paired(CounterpartTerms was, CounterpartTerms now, Map<String, String> matches) {
  final left = [...now.lines];
  CounterpartLine? take(bool Function(CounterpartLine) test) {
    final found = left.where(test).firstOrNull;
    left.remove(found);
    return found;
  }

  final byId = {
    for (final l in was.lines) l: take((x) => x.id == l.id || matches[l.id] == x.id || matches[x.id] == l.id),
  };
  return [
    for (final MapEntry(key: l, value: found) in byId.entries)
      (l, found ?? take((x) => x.description == l.description)),
    for (final l in left) (null, l),
  ];
}

/// Whether the two lines of [pair] are equal in thing, quantity and price.
bool _sameLine(_Pair pair) => switch (pair) {
  (final a?, final b?) => _sameThing(a, b) && a.quantity == b.quantity && a.samePrice(b),
  _ => false,
};

/// Why no limit takes [pair] over, with its line: it came, went or is another thing; null where it is the same thing.
(LimitReason, String)? _otherThing(_Pair pair) => switch (pair) {
  (null, final now?) => (LimitReason.lineNew, now.description),
  (final was?, null) => (LimitReason.lineGone, was.description),
  (final was?, final now?) when !_sameThing(was, now) => (LimitReason.thing, now.description),
  _ => null,
};
