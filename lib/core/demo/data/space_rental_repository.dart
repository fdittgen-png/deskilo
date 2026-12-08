// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the Demo's rate cards and rentals, held in memory and priced as the server's one quote prices them
// (price_rule_quote, 1118): the place's own lines or, while it has none and its fallback is on, its parent's; in the
// unit a length was chosen in, else the cheapest unit; the band that holds the count. A booking for the rental is made
// through [book] when the Demo wires one, so the place reads as taken.
import 'package:timezone/timezone.dart' as tz;

import '../../../features/money/domain/price_units.dart';
import '../../../features/money/domain/space_rental.dart';

/// Books [place] for the customer from [startsAt] to [endsAt]; the booking's id.
typedef DemoRentalBook =
    Future<String> Function({
      required String workspaceId,
      required String customerId,
      required RentalPlace place,
      required DateTime startsAt,
      required DateTime endsAt,
    });

class FakeSpaceRentalRepository implements SpaceRentalRepository {
  FakeSpaceRentalRepository({this.book, this.parentOf, tz.Location? location, this.rules = const PriceUnitRules()})
    : location = location ?? tz.UTC;

  /// Books the rented place for the customer; the Demo's reservations, when wired.
  final DemoRentalBook? book;

  /// The place [place] belongs to (a seat's table, a table's office, an office's level); null for a level.
  final RentalPlace? Function(RentalPlace place)? parentOf;

  /// The business's clock and booking rules: how many units a span holds.
  final tz.Location location;
  final PriceUnitRules rules;

  final prices = <({String workspaceId, PriceRuleLine line})>[];
  final takesParent = <({String workspaceId, String placeId})>{};
  final rentals =
      <({String requestId, String customerId, RentalPlace place, DateTime startsAt, DateTime endsAt, int amountCents})>[];
  var _ids = 0;

  @override
  Future<List<PriceRuleLine>> lines(String workspaceId) async => [
    for (final p in prices)
      if (p.workspaceId == workspaceId) p.line,
  ];

  @override
  Future<Set<String>> fallbacks(String workspaceId) async => {
    for (final f in takesParent)
      if (f.workspaceId == workspaceId) f.placeId,
  };

  @override
  Future<void> setLines(String workspaceId, RentalPlace place, List<PriceRuleLine> lines) async {
    if (rateCardProblem(lines) == RateCardProblem.overlap) {
      throw StateError('DKK42: the bands of one place and unit overlap');
    }
    prices.removeWhere((p) => p.workspaceId == workspaceId && p.line.place.id == place.id);
    for (final l in lines) {
      prices.add((
        workspaceId: workspaceId,
        line: PriceRuleLine(
          id: 'line-${++_ids}',
          place: place,
          unit: l.unit,
          fromUnits: l.fromUnits,
          toUnits: l.toUnits,
          mode: l.mode,
          priceMinor: l.priceMinor,
        ),
      ));
    }
  }

  @override
  Future<void> setFallback(String workspaceId, RentalPlace place, {required bool on}) async {
    final row = (workspaceId: workspaceId, placeId: place.id);
    on ? takesParent.add(row) : takesParent.remove(row);
  }

  /// The lines that price [place]: its own, or while it has none and takes its parent's, the parent's (and so on up).
  List<PriceRuleLine> _effective(String workspaceId, RentalPlace place) {
    RentalPlace? at = place;
    while (at != null) {
      final here = at;
      final own = [
        for (final p in prices)
          if (p.workspaceId == workspaceId && p.line.place.id == here.id) p.line,
      ];
      if (own.isNotEmpty || !takesParent.contains((workspaceId: workspaceId, placeId: here.id))) return own;
      at = parentOf?.call(here);
    }
    return const [];
  }

  @override
  Future<RentalQuote?> quote(
    String workspaceId,
    RentalPlace place,
    DateTime from,
    DateTime to, {
    PriceUnit? unit,
  }) async {
    RentalQuote? best;
    for (final l in _effective(workspaceId, place)) {
      if (unit != null && l.unit != unit) continue;
      final n = priceUnitsIn(l.unit.wire, from, to, location, rules);
      if (n == null || n < l.fromUnits || (l.toUnits != null && n > l.toUnits!)) continue;
      final amount = l.mode == PriceLineMode.flat ? l.priceMinor : n * l.priceMinor;
      if (best == null || amount < best.amountMinor) {
        best = RentalQuote(
          lineId: l.id ?? '',
          owner: l.place,
          unit: l.unit,
          mode: l.mode,
          units: n,
          unitPriceMinor: l.priceMinor,
          amountMinor: amount,
        );
      }
    }
    return best;
  }

  @override
  Future<SpaceRented> rent(String workspaceId, SpaceRentalAsk ask) async {
    for (final r in rentals) {
      if (r.requestId == ask.requestId) {
        return (reservationId: 'rental-${ask.requestId}', endsAt: r.endsAt, amountCents: r.amountCents);
      }
    }
    final (unit, n) = (ask.unit, ask.units);
    final end = unit != null && n != null
        ? priceUnitSpanEnd(unit.wire, ask.startsAt, n, location, rules)
        : ask.endsAt;
    if (end == null || !end.isAfter(ask.startsAt)) throw StateError('DKK41: one place, and an end after the start');
    final q = await quote(workspaceId, ask.place, ask.startsAt, end, unit: unit);
    if (q == null) throw StateError('DKK38: the place has no rental price for this length');
    final id =
        await book?.call(
          workspaceId: workspaceId,
          customerId: ask.customerId,
          place: ask.place,
          startsAt: ask.startsAt,
          endsAt: end,
        ) ??
        'rental-${ask.requestId}';
    rentals.add((
      requestId: ask.requestId,
      customerId: ask.customerId,
      place: ask.place,
      startsAt: ask.startsAt,
      endsAt: end,
      amountCents: q.amountMinor,
    ));
    return (reservationId: id, endsAt: end, amountCents: q.amountMinor);
  }
}
