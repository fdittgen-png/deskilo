// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the Demo's rate cards and rentals, held in memory and priced as the server's one quote prices them
// (price_rule_quote, 1118): the place's own lines or, while it has none and its fallback is on, its parent's; in the
// unit a length was chosen in, else the cheapest unit; the band that holds the count. A booking for the rental is made
// through [book] when the Demo wires one, so the place reads as taken. [seedOneOfEachKind] prices and rents the Demo's
// places, one of each kind, in the space's own clock.
import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../../features/money/domain/price_units.dart';
import '../../../features/money/domain/space_rental.dart';
import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';

/// The server's refusals of a rental, each with its code and its words: a customer not billed here, a place without a price
/// for the length, and of a whole site a request without a range or prices, floors that are not the site's any more, an
/// amount that is not the one shown, a place booked then, and a request id used for something else.
const rentalCustomerUnknown = PostgrestException(
  message: 'the customer is archived or not a billing customer here',
  code: DkCode.dkk39,
  details: 'space_rental_customer_unknown',
);
const rentalWithoutPrice = PostgrestException(
  message: 'the place has no rental price for this length',
  code: DkCode.dkk38,
);
const siteRentalInvalid = PostgrestException(message: 'invalid rental', code: DkCode.dkk41);
const rentalSiteChanged = PostgrestException(message: 'site changed', code: DkCode.dkk41);
const rentalPriceChanged = PostgrestException(message: 'price changed', code: DkCode.dkk38);
const rentalPlaceTaken = PostgrestException(
  message: 'the place is taken at that time',
  code: PgCode.exclusionViolation,
);
const rentalRequestUsed = PostgrestException(
  message: 'this request id already holds another request',
  code: DkCode.dkg30,
);

/// Books the place named by its one id for the customer from [startsAt] to [endsAt]; the booking's id.
typedef DemoRentalBook =
    Future<String> Function(
      String workspaceId,
      String customerId,
      ({String? levelId, String? officeId, String? deskId, String? seatId}) place,
      DateTime startsAt,
      DateTime endsAt,
    );

class FakeSpaceRentalRepository implements SpaceRentalRepository {
  FakeSpaceRentalRepository({
    this.book,
    this.parentOf,
    this.knowsCustomer,
    this.refuse,
    tz.Location? location,
    this.rules = const PriceUnitRules(),
  }) : location = location ?? tz.UTC;

  /// Books the rented place for the customer; the Demo's reservations, when wired.
  final DemoRentalBook? book;

  /// Whether the business bills this customer today; everyone, when not wired.
  final bool Function(String workspaceId, String customerId)? knowsCustomer;

  /// Throws the server's refusal of a place that may not be rented out then, before its price is looked for; the Demo's
  /// rented floors, when wired.
  final void Function(RentalPlace place, DateTime startsAt, DateTime endsAt)? refuse;

  /// The place [place] belongs to (a seat's table, a table's office, an office's level); null for a level.
  final RentalPlace? Function(RentalPlace place)? parentOf;

  /// The business's clock and booking rules: how many units a span holds.
  final tz.Location location;
  final PriceUnitRules rules;

  final prices = <({String workspaceId, PriceRuleLine line})>[];
  final takesParent = <({String workspaceId, String placeId})>{};
  /// The parents [seedOneOfEachKind] knows, by the place's id.
  final _parents = <String, RentalPlace>{};
  final rentals =
      <
        ({
          String requestId,
          String customerId,
          RentalPlace place,
          DateTime startsAt,
          DateTime endsAt,
          int amountCents,
        })
      >[];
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
  Future<void> setLines(
    String workspaceId,
    RentalPlace place,
    List<PriceRuleLine> lines, {
    String? practitionerId,
  }) async {
    if (rateCardProblem(lines) == RateCardProblem.overlap) {
      throw const PostgrestException(message: 'the bands of one place and unit overlap', code: DkCode.dkk42);
    }
    prices.removeWhere((p) =>
        p.workspaceId == workspaceId && p.line.place.id == place.id && p.line.practitionerId == practitionerId);
    for (final l in lines) {
      prices.add((
        workspaceId: workspaceId,
        line: PriceRuleLine(
          id: 'line-${++_ids}',
          place: place,
          practitionerId: practitionerId,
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
      at = parentOf?.call(here) ?? _parents[here.id];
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
    if (end == null || !end.isAfter(ask.startsAt)) {
      throw const PostgrestException(message: 'one place, and an end after the start', code: DkCode.dkk41);
    }
    if (knowsCustomer?.call(workspaceId, ask.customerId) == false) {
      throw rentalCustomerUnknown;
    }
    refuse?.call(ask.place, ask.startsAt, end);
    final q = await quote(workspaceId, ask.place, ask.startsAt, end, unit: unit);
    if (q == null) {
      throw rentalWithoutPrice;
    }
    final p = ask.place;
    final id =
        await book?.call(
          workspaceId,
          ask.customerId,
          (
            levelId: p.kind == RentalPlaceKind.level ? p.id : null,
            officeId: p.kind == RentalPlaceKind.office ? p.id : null,
            deskId: p.kind == RentalPlaceKind.desk ? p.id : null,
            seatId: p.kind == RentalPlaceKind.seat ? p.id : null,
          ),
          ask.startsAt,
          end,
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

  /// #4720 -- the Demo's rate cards and rentals: one place of each kind rented to [customerId], each by its own rate
  /// card, and the second seat taking its table's prices; every time in the space's clock, from [today].
  ///   the level   by the day, 1–4 days €600 each, from 5 days €500 each; one day, the Monday after next
  ///   the office  by the hour €35, the half day €90, the day €160; next Saturday 9:00–17:00, as picked
  ///               (the day is cheaper than eight hours or two halves)
  ///   the table   by the day €45, by the week €200; three days, Tuesday to Thursday next week
  ///   a seat      by the hour €6; three hours next Monday from 9:00
  ///   the other   no prices of its own: it takes the table's
  void seedOneOfEachKind(
    String workspaceId,
    DateTime today, {
    required String customerId,
    required ({String level, String office, String desk, List<String> seats}) places,
  }) {
    final lv = (kind: RentalPlaceKind.level, id: places.level);
    final of = (kind: RentalPlaceKind.office, id: places.office);
    final dk = (kind: RentalPlaceKind.desk, id: places.desk);
    final s1 = (kind: RentalPlaceKind.seat, id: places.seats.first);
    final s2 = (kind: RentalPlaceKind.seat, id: places.seats.last);
    _parents.addAll({places.office: lv, places.desk: of, for (final s in places.seats) s: dk});
    PriceRuleLine line(RentalPlace place, PriceUnit unit, int cents, {int from = 1, int? to}) =>
        PriceRuleLine(place: place, unit: unit, fromUnits: from, toUnits: to, priceMinor: cents);
    final t = tz.TZDateTime.from(today, location);
    DateTime day(int ahead, int hour) => tz.TZDateTime(location, t.year, t.month, t.day + ahead, hour).toUtc();
    final toSaturday = (DateTime.saturday - t.weekday) % 7;
    final toMonday = (DateTime.monday - t.weekday + 6) % 7 + 1;
    Future<void> rentOne(String request, RentalPlace place, DateTime start, {DateTime? end, PriceUnit? unit, int? n}) =>
        rent(workspaceId, (
          requestId: request,
          customerId: customerId,
          place: place,
          startsAt: start,
          endsAt: end,
          unit: unit,
          units: n,
        ));
    unawaited(() async {
      await setLines(workspaceId, lv, [line(lv, PriceUnit.day, 60000, to: 4), line(lv, PriceUnit.day, 50000, from: 5)]);
      await setLines(workspaceId, of, [
        line(of, PriceUnit.hour, 3500),
        line(of, PriceUnit.halfDay, 9000),
        line(of, PriceUnit.day, 16000),
      ]);
      await setLines(workspaceId, dk, [line(dk, PriceUnit.day, 4500), line(dk, PriceUnit.week, 20000)]);
      await setLines(workspaceId, s1, [line(s1, PriceUnit.hour, 600)]);
      await setFallback(workspaceId, s2, on: true);
      await rentOne('demo-rental-saturday', of, day(toSaturday, 9), end: day(toSaturday, 17));
      await rentOne('demo-rental-seat', s1, day(toMonday, 9), unit: PriceUnit.hour, n: 3);
      await rentOne('demo-rental-desk', dk, day(toMonday + 1, 9), unit: PriceUnit.day, n: 3);
      await rentOne('demo-rental-level', lv, day(toMonday + 7, 9), unit: PriceUnit.day, n: 1);
    }());
  }
}
