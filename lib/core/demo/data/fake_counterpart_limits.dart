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
  String place(CounterpartLine l) => matches[l.id] ?? l.id;
  Map<String, CounterpartLine> lines(CounterpartTerms t) => {for (final l in t.lines) place(l): l};
  final (now, was) = (lines(asked), lines(first));
  final standing = own == null ? null : lines(own);
  WeighedChange asks(LimitReason why, {String line = '', num from = 0, num to = 0, bool overAmount = false}) =>
      WeighedChange(limit: limit, asks: why, line: line, was: from, now: to, overAmount: overAmount);
  bool over(num a, num b) => limit.percentTenths != null && (b - a).abs() * 1000 > a * limit.percentTenths!;
  bool dear(num cents) => limit.cents != null && cents.abs() > limit.cents!;

  final (cost, costNow) = (_cost(first), _cost(asked));

  if (standing != null && _sameLines(standing, now)) return null;
  if (limit.isEmpty) return asks(LimitReason.noLimit);
  if (asked.currency != first.currency) return asks(LimitReason.currency);
  for (final before in [was, ?standing]) {
    if (_otherThing(before, now) case (final why, final line)?) return asks(why, line: line);
  }
  // a total that its own lines do not give measures nothing
  if (cost != first.netCents || costNow != asked.netCents) return asks(LimitReason.unknown);
  final overPercent = over(cost, costNow);
  if (overPercent || dear(costNow - cost)) {
    return asks(LimitReason.total, from: cost, to: costNow, overAmount: !overPercent);
  }
  for (final MapEntry(:key, :value) in now.entries) {
    final had = was[key]!;
    // each of the two in money too, so that a higher price is not made up for by a smaller quantity
    for (final (why, from, to, times) in [
      (LimitReason.price, had.unitPriceCents, value.unitPriceCents, had.quantity),
      (LimitReason.quantity, had.quantity, value.quantity, had.unitPriceCents),
    ]) {
      final overPercent = over(from, to);
      if (overPercent || dear((to - from) * times)) {
        return asks(why, line: value.description, from: from, to: to, overAmount: !overPercent);
      }
    }
  }
  return WeighedChange(limit: limit);
}

/// What the lines of [terms] cost together, each rounded to the cent.
int _cost(CounterpartTerms terms) => terms.lines.fold(0, (sum, l) => sum + (l.quantity * l.unitPriceCents).round());

/// Whether two lines say the same thing in the same unit.
bool _sameThing(CounterpartLine a, CounterpartLine b) => a.description == b.description && a.unitCode == b.unitCode;

/// Whether the lines [a] and [b], by their place, are equal in thing, quantity and price.
bool _sameLines(Map<String, CounterpartLine> a, Map<String, CounterpartLine> b) =>
    a.length == b.length &&
    b.entries.every((e) {
      final had = a[e.key];
      return had != null &&
          _sameThing(had, e.value) &&
          had.quantity == e.value.quantity &&
          had.unitPriceCents == e.value.unitPriceCents;
    });

/// The first line that came, went or is another thing between [before] and [now]; null where there is none.
(LimitReason, String)? _otherThing(Map<String, CounterpartLine> before, Map<String, CounterpartLine> now) {
  for (final MapEntry(:key, :value) in now.entries) {
    final had = before[key];
    if (had == null) return (LimitReason.lineNew, value.description);
    if (!_sameThing(had, value)) return (LimitReason.thing, value.description);
  }
  final gone = before.keys.where((k) => !now.containsKey(k)).firstOrNull;
  return gone == null ? null : (LimitReason.lineGone, before[gone]!.description);
}
