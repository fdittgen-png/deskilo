// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the Demo's rate cards and rentals, held in memory and priced as the server's one quote prices them
// (price_rule_quote, 1118): the place's own lines or, while it has none and its fallback is on, its parent's; in the
// unit a length was chosen in, else the cheapest unit; the band that holds the count. A booking for the rental is made
// through [book] when the Demo wires one, so the place reads as taken. [seedOneOfEachKind] prices and rents the Demo's
// places, one of each kind, in the space's own clock.
import 'dart:convert';

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../codes/dk_code.dart';
import '../../codes/pg_code.dart';
import '../../data/app_failure_from.dart';
import '../../failure/app_failure.dart';
import 'demo_rental_charges.dart';
import 'demo_rentals_domain.dart';

/// The server's refusals of a rental, each with its code and its words: a customer not billed here, a place without a price
/// for the length, and of a whole site a request without a range or prices, floors that are not the site's any more, an
/// amount that is not the one shown, a place booked then, and a request id used for something else.
const rentalCustomerUnknown = PostgrestException(
  message: 'the customer is archived or not on record here',
  code: DkCode.dkk39,
  details: 'space_rental_customer_unknown',
);
const rentalCustomersOff = PostgrestException(
  message: 'customers for invoices are not switched on',
  code: DkCode.dkk40,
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

  /// Whether the business rents to this customer or member today; everyone, when not wired.
  final bool Function(String workspaceId, String customerId)? knowsCustomer;

  /// Throws the server's refusal of a place that may not be rented out then, before its price is looked for; the Demo's
  /// rented floors, when wired.
  final void Function(RentalPlace place, DateTime startsAt, DateTime endsAt)? refuse;

  /// Keeps what each rental is charged, for the invoices; the Demo's, when wired.
  DemoRentalCharges? charges;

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
  }) async => _keepLines(workspaceId, place, lines, practitionerId: practitionerId);

  /// Makes [lines] the prices of [place]: what [setLines] does, in one step.
  void _keepLines(String workspaceId, RentalPlace place, List<PriceRuleLine> lines, {String? practitionerId}) {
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
          // a line of one practitioner is their price alone: the server quotes it to nobody else
          if (p.workspaceId == workspaceId && p.line.place.id == here.id && p.line.practitionerId == null) p.line,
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
  }) async => _priceOf(workspaceId, place, from, to, unit: unit);

  /// The lowest price of [place] from [from] to [to]: what [quote] answers, in one step.
  RentalQuote? _priceOf(String workspaceId, RentalPlace place, DateTime from, DateTime to, {PriceUnit? unit}) {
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
    final q = _priceOf(workspaceId, ask.place, ask.startsAt, end, unit: unit);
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
    charge(workspaceId, ask, id, end, q);
    return (reservationId: id, endsAt: end, amountCents: q.amountMinor);
  }

  /// The VAT inside a rental's amount, in percent: none, unless the space says otherwise.
  double get chargedVatPercent => 0;

  /// Keeps the charge of the rental [ask], booked as [reservationId] until [end] at the price [quote].
  void charge(String workspaceId, SpaceRentalAsk ask, String reservationId, DateTime end, RentalQuote quote) =>
      charges?.charges.add((
        chargeId: 'charge-${ask.requestId}',
        workspaceId: workspaceId,
        reservationId: reservationId,
        memberId: ask.customerId,
        place: ask.place,
        startsAt: ask.startsAt,
        endsAt: end,
        quote: quote,
        vatPercent: chargedVatPercent,
      ));

  /// #4720 -- the Demo's rate cards and rentals: one place of each kind rented to [customerId], each by its own rate
  /// card, and the second seat taking its table's prices; every time in the space's clock, from [today].
  ///   the level   by the day, 1–4 days €600 each, from 5 days €500 each; one day, the Monday after next
  ///   the office  by the hour €35, the half day €90, the day €160; next Saturday 9:00–17:00, as picked
  ///               (the day is cheaper than eight hours or two halves)
  ///   the table   by the day €45, by the week €200; the first three free days from next Tuesday
  ///   a seat      by the hour €6; three hours next Monday from 9:00
  ///   the other   no prices of its own: it takes the table's
  /// All of it stands when this returns, so that nothing read afterwards changes. A place that is [taken] then leaves its
  /// rental out; [lay] keeps the booking of the others under the name of the rental.
  void seedOneOfEachKind(
    String workspaceId,
    DateTime today, {
    required String customerId,
    required ({String level, String office, String desk, List<String> seats}) places,
    required bool Function(RentalPlace place, DateTime startsAt, DateTime endsAt) taken,
    required void Function(String id, RentalPlace place, DateTime startsAt, DateTime endsAt) lay,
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
    bool rentOne(String id, RentalPlace place, DateTime start, {DateTime? until, PriceUnit? unit, int? n}) {
      final end = until ?? priceUnitSpanEnd(unit!.wire, start, n!, location, rules)!;
      if (taken(place, start, end)) return false;
      final price = _priceOf(workspaceId, place, start, end, unit: unit)!;
      lay(id, place, start, end);
      rentals.add((
        requestId: id,
        customerId: customerId,
        place: place,
        startsAt: start,
        endsAt: end,
        amountCents: price.amountMinor,
      ));
      final ask = (
        requestId: id,
        customerId: customerId,
        place: place,
        startsAt: start,
        endsAt: until,
        unit: unit,
        units: n,
      );
      charge(workspaceId, ask, id, end, price);
      return true;
    }

    _keepLines(workspaceId, lv, [line(lv, PriceUnit.day, 60000, to: 4), line(lv, PriceUnit.day, 50000, from: 5)]);
    _keepLines(workspaceId, of, [
      line(of, PriceUnit.hour, 3500),
      line(of, PriceUnit.halfDay, 9000),
      line(of, PriceUnit.day, 16000),
    ]);
    _keepLines(workspaceId, dk, [line(dk, PriceUnit.day, 4500), line(dk, PriceUnit.week, 20000)]);
    _keepLines(workspaceId, s1, [line(s1, PriceUnit.hour, 600)]);
    takesParent.add((workspaceId: workspaceId, placeId: s2.id));
    rentOne('demo-rental-saturday', of, day(toSaturday, 9), until: day(toSaturday, 17));
    rentOne('demo-rental-seat', s1, day(toMonday, 9), unit: PriceUnit.hour, n: 3);
    rentOne('demo-rental-level', lv, day(toMonday + 7, 9), unit: PriceUnit.day, n: 1);
    // the seats at the table have bookings of their own every week: the rental starts on the first day with three free ones
    for (var d = 1; d < 15 && !rentOne('demo-rental-desk', dk, day(toMonday + d, 9), unit: PriceUnit.day, n: 3); d++) {}
  }
}

/// What a repeated rental asks of its space: whether a booking holds the place then, or one it is in, or one in it; and the
/// VAT inside every amount, in percent.
typedef DemoRentalSpace = ({
  bool Function(RentalPlace place, DateTime startsAt, DateTime endsAt)? taken,
  double Function() vatPercent,
});

/// Rentals that repeat, too: the dates of the one shared walk, refused with the server's codes and booked all or nothing apart
/// from the taken dates.
class FakeRentalSeriesRepository extends FakeSpaceRentalRepository implements RentalSeriesRepository {
  FakeRentalSeriesRepository({
    super.book,
    super.knowsCustomer,
    super.refuse,
    super.location,
    this.space,
  });

  /// The space's bookings and VAT, when the Demo wires them. Without them the rentals of the place itself say what is taken,
  /// and no VAT is charged.
  final DemoRentalSpace? space;

  @override
  double get chargedVatPercent => space?.vatPercent() ?? 0;

  final _answered = <String, ({RentalSeriesAsk ask, String customerId, RentalSeriesBooked answer})>{};

  bool _taken(RentalPlace place, RentalWindow w) =>
      space?.taken?.call(place, w.startsAt, w.endsAt) ??
      rentals.any((r) => r.place == place && r.startsAt.isBefore(w.endsAt) && w.startsAt.isBefore(r.endsAt));

  /// The dates of [ask], or the server's refusal of a repeat that has none.
  List<RentalWindow> _windows(RentalSeriesAsk ask) {
    final (:windows, :problem, :day) = rentalSeriesWindows(ask, location, rules);
    if (problem == null) return windows;
    throw PostgrestException(
      message: 'the series cannot be booked as it stands',
      code: problem == RentalSeriesProblem.tooMany ? DkCode.dkk34 : DkCode.dkk41,
      details: jsonEncode({
        'reason': ?switch (problem) {
          RentalSeriesProblem.untilBeforeStart => 'series_until_before_start',
          RentalSeriesProblem.overlap => 'series_dates_overlap',
          _ => null,
        },
        if (problem == RentalSeriesProblem.tooMany) 'dates': maxRentalSeriesDates,
        'series_date': ?_isoDay(day),
      }),
    );
  }

  static String? _isoDay(DateTime? day) => day?.toIso8601String().substring(0, 10);

  /// [refusal] with the date of the series it is about, as the server names it.
  static PostgrestException _on(DateTime day, Refusal refusal) {
    final said = refusal.details ?? '';
    return PostgrestException(
      message: refusal.message ?? '',
      code: refusal.code,
      details: jsonEncode({
        if (said.startsWith('{')) ...jsonDecode(said) as Map<String, Object?> else if (said.isNotEmpty) 'reason': said,
        'series_date': _isoDay(day),
      }),
    );
  }

  @override
  Future<RentalSeriesDates> seriesDates(RentalSeriesAsk ask) async => RentalSeriesDates([
    for (final w in _windows(ask))
      if (_taken(ask.place, w) case final taken)
        (
          day: w.day,
          taken: taken,
          amountMinor: taken
              ? null
              : (await quote(ask.workspaceId, ask.place, w.startsAt, w.endsAt, unit: ask.unit))?.amountMinor,
          vatPercent: space?.vatPercent() ?? 0,
        ),
  ]);

  @override
  Future<RentalSeriesBooked> rentSeries(
    RentalSeriesAsk ask, {
    required String requestId,
    required String customerId,
  }) async {
    final windows = _windows(ask);
    if (_answered[requestId] case final before?) {
      if (before.ask == ask && before.customerId == customerId) return before.answer;
      throw rentalRequestUsed;
    }
    if (knowsCustomer?.call(ask.workspaceId, customerId) == false) throw rentalCustomerUnknown;
    final free = [
      for (final w in windows)
        if (!_taken(ask.place, w)) w,
    ];
    // every date is asked before the first is booked: a refusal leaves nothing behind
    for (final w in free) {
      try {
        refuse?.call(ask.place, w.startsAt, w.endsAt);
        final price = await quote(ask.workspaceId, ask.place, w.startsAt, w.endsAt, unit: ask.unit);
        if (price == null) throw rentalWithoutPrice;
      } on Object catch (e, st) {
        // raised on with the date it is about
        if (appFailureFrom(e) case final Refusal refusal) Error.throwWithStackTrace(_on(w.day, refusal), st);
        rethrow;
      }
    }
    if (free.isEmpty) {
      throw const PostgrestException(
        message: 'the place is taken on every date of the series',
        code: PgCode.exclusionViolation,
        details: '{"reason": "series_all_taken"}',
      );
    }
    var amount = 0;
    final reservations = <RentalSeriesDateBooked>[];
    for (final (i, w) in free.indexed) {
      final rented = await rent(ask.workspaceId, (
        requestId: '$requestId/$i',
        customerId: customerId,
        place: ask.place,
        startsAt: w.startsAt,
        endsAt: w.endsAt,
        unit: ask.unit,
        units: ask.units,
      ));
      amount += rented.amountCents;
      reservations.add((reservationId: rented.reservationId, startsAt: w.startsAt));
    }
    final answer = (
      booked: free.length,
      reservations: reservations,
      taken: [
        for (final w in windows)
          if (!free.contains(w)) w.day,
      ],
      amountCents: amount,
    );
    _answered[requestId] = (ask: ask, customerId: customerId, answer: answer);
    return answer;
  }
}
