// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the Demo's rentals, one store per space, built when first read and kept for the session. In Pézenas
// one place of each kind has its rate card and is rented to the billing customer Atelier Lumi, booked in the space's
// reservations for the customer, so the plan and the calendars read it as taken.
import 'package:timezone/timezone.dart' as tz;

import '../codes/dk_code.dart';
import '../trace/trace_logger.dart';
import 'data/demo_booking_refusal.dart';
import 'data/demo_feature_gate.dart';
import 'data/demo_rental_charges.dart';
import 'data/demo_rentals_domain.dart';
import 'data/demo_workspace_domain.dart';
import 'data/fake_business_links.dart';
import 'data/floor_plan_repository.dart';
import 'data/money/standalone/demo_rental_lines.dart' show demoRentalInvoiced;
import 'data/reservations/demo_reservation_create.dart';
import 'data/reservations/demo_reservations_domain.dart';
import 'data/space_rental_repository.dart';
import 'demo_fixture.dart';
import 'demo_past_rentals.dart';
import 'demo_space_ids.dart';
import 'demo_spaces.dart';
import 'seed/demo_billing_customer_seed.dart' show demoKesslerCustomerId;
import 'seed/demo_session_facts.dart' show demoStudioARoomId, demoTreatmentRoomId;
import 'seed/demo_space_seed.dart';
import 'seed/demo_studio_activities.dart' show demoStudioTutorId;

/// The time zone the Demo's home space counts its rental units in.
const _timezone = 'Europe/Paris';

/// How far before its end a rental's last day is looked up, as the server does.
const Duration _lastInstant = Duration(seconds: 1);

/// [_timezone] as the clock the days of a rental are counted on.
tz.Location get _location => tz.timeZoneDatabase.locations[_timezone] ?? tz.UTC;

/// Studio Brighton's rate cards for everybody, in pence: one price an hour for each room it hires out.
final demoStudioRates = <PriceRuleLine>[
  for (final (room, price) in const [(demoTreatmentRoomId, 1800), (demoStudioARoomId, 3000)])
    PriceRuleLine(
      id: 'demo-rate-$room',
      place: (kind: RentalPlaceKind.sessionRoom, id: room),
      unit: PriceUnit.hour,
      priceMinor: price,
    ),
];

/// What Priya pays for a room she hires for clients of her own: she is a member of the studio, and has the member's rate, in
/// pence an hour, where everybody else pays [demoStudioRates].
const _studioMemberRates = <PriceRuleLine>[
  PriceRuleLine(
    id: 'demo-rate-member-priya',
    place: (kind: RentalPlaceKind.sessionRoom, id: demoTreatmentRoomId),
    practitionerId: demoStudioTutorId,
    unit: PriceUnit.hour,
    priceMinor: 1200,
  ),
];

final _made = Expando<Map<DemoSpaceKey, FakeRentalSeriesRepository>>('demo rentals');

/// Refuses a place on a rented floor of [key]'s space that its lease does not allow; the days are the business's own.
void Function(RentalPlace, DateTime, DateTime) _refusalsOf(DemoFixture fixture, DemoSpaceKey key) =>
    (place, startsAt, endsAt) {
      final plan = fixture.space(key).floorPlan;
      final desk = switch (place.kind) {
        RentalPlaceKind.seat => plan.seats.where((s) => s.id == place.id).firstOrNull?.deskId,
        RentalPlaceKind.desk => place.id,
        _ => null,
      };
      final office = place.kind == RentalPlaceKind.office
          ? place.id
          : plan.desks.where((d) => d.id == desk).firstOrNull?.officeId;
      fixture.stores.at(key).figures.contracts.rooms.refuseCustomer(
        levelId: place.kind == RentalPlaceKind.level
            ? place.id
            : plan.offices.where((o) => o.id == office).firstOrNull?.levelId,
        officeId: office,
        first: tz.TZDateTime.from(startsAt, _location),
        // the last day is the one the last second falls on: an end at midnight belongs to the day before
        last: tz.TZDateTime.from(endsAt.subtract(_lastInstant), _location),
      );
    };

/// The place with every place it is in, by their ids: a seat's table, its office and its floor.
Set<String> _chainOf(FakeFloorPlanRepository plan, {String? seat, String? desk, String? office, String? level}) {
  final deskId = desk ?? plan.seats.where((s) => s.id == seat).firstOrNull?.deskId;
  final officeId = office ?? plan.desks.where((d) => d.id == deskId).firstOrNull?.officeId;
  final levelId = level ?? plan.offices.where((o) => o.id == officeId).firstOrNull?.levelId;
  return {?seat, ?deskId, ?officeId, ?levelId};
}

/// Whether a live booking of [key]'s space holds a place then, or one it is in, or one in it.
bool Function(RentalPlace, DateTime, DateTime) _bookedIn(DemoFixture fixture, DemoSpaceKey key) => (place, from, to) {
  final plan = fixture.space(key).floorPlan;
  final here = _chainOf(
    plan,
    seat: place.kind == RentalPlaceKind.seat ? place.id : null,
    desk: place.kind == RentalPlaceKind.desk ? place.id : null,
    office: place.kind == RentalPlaceKind.office ? place.id : null,
    level: place.kind == RentalPlaceKind.level ? place.id : null,
  );
  return fixture.spaceReservations.at(key).reservations.any((r) {
    if (r.workspaceId != key.id || !r.coversRange(from, to)) return false;
    final there = _chainOf(plan, seat: r.seatId, desk: r.deskId, office: r.officeId, level: r.levelId);
    return here.contains(r.seatId ?? r.deskId ?? r.officeId ?? r.levelId) || there.contains(place.id);
  });
};

/// The standard VAT rate of [key]'s space in percent; zero where it charges none.
double _vatOf(DemoFixture fixture, DemoSpaceKey key) =>
    fixture.workspaces.workspaces.any((w) => w.id == key.id && w.vatRegime == 'vat_registered')
    ? fixture.space(key).money.defaultVatPercent
    : 0;

/// What the charges of [key]'s rentals are read against: the space's own invoices, bookings and names.
DemoRentalBooks _booksOf(DemoFixture fixture, DemoSpaceKey key) => (
  invoices: () => fixture.spaceMoney.at(key).invoices,
  booking: (id) => fixture.spaceReservations.at(key).reservations.where((r) => r.id == id).firstOrNull,
  customer: (id) {
    final known = fixture.stores.at(key).billingCustomers.of(key.id);
    final billed = known.where((c) => c.subjectId == id).firstOrNull?.displayName ?? '';
    return billed.isNotEmpty ? billed : fixture.space(key).workspaces.nameOf(id);
  },
  place: (place) => _nameOf(fixture.space(key).floorPlan, place),
  local: (at) => tz.TZDateTime.from(at, _location),
  currency: key.currency,
);

/// Whether [customerId] may rent in [key]'s space, as the server decides: whoever is on record there, a billing customer
/// that is not archived or a member who is active or paused, and never a kiosk. Throws while the pages of money are off,
/// and for a billing customer while the function that keeps them is off.
bool _rents(DemoFixture fixture, DemoSpaceKey key, String workspaceId, String customerId) {
  final functions = DemoMoneyFunctions(fixture.space(key).workspaces);
  if (!functions.isOn(WorkspaceFeature.moneyTab, workspaceId)) throw rentalCustomersOff;
  final billed = fixture.stores.at(key).billingCustomers.of(workspaceId).where((c) => c.subjectId == customerId);
  if (billed.isNotEmpty) {
    if (billed.first.archived) return false;
    if (!functions.isOn(WorkspaceFeature.billingCustomers, workspaceId)) throw rentalCustomersOff;
    return true;
  }
  return workspaceId == key.id && fixture.space(key).workspaces.isOnRecord(customerId);
}

/// Refuses that whoever rents a place cancels it, as the server does for everybody who holds neither the bookings nor the
/// billing: the business that rents it out ends it.
void Function(Reservation) _refuseCancelOf(DemoFixture fixture, DemoSpaceKey key) => (booking) {
  final state = fixture.space(key).workspaces;
  final space = state.target(key.id);
  if (!booking.rented || space == null) return;
  final held = effectivePermissions(state.myMember, space);
  if (held.contains(WorkspacePermission.manageReservations) || held.contains(WorkspacePermission.manageBilling)) return;
  throw demoBookingRefusal(
    message: 'a rented booking is changed by the business',
    code: DkCode.dkk46,
    details: '{"reason": "business_changes"}',
  );
};

/// The name of [place] on [plan]; empty for one that is not on it.
String _nameOf(FakeFloorPlanRepository plan, RentalPlace place) =>
    switch (place.kind) {
      RentalPlaceKind.level => plan.levels.where((l) => l.id == place.id).firstOrNull?.name,
      RentalPlaceKind.office => plan.offices.where((o) => o.id == place.id).firstOrNull?.name,
      RentalPlaceKind.desk => plan.desks.where((d) => d.id == place.id).firstOrNull?.name,
      RentalPlaceKind.seat => plan.seats.where((s) => s.id == place.id).firstOrNull?.name,
      RentalPlaceKind.sessionRoom => null,
    } ??
    '';

/// Refuses to move a booking whose rental is on an invoice, as the server does: the invoice names its time and place; and
/// so is every other rented one, whoever asks: its rent was agreed for its place and its times.
void Function(String) _refuseMoveOf(DemoRentalCharges rentals) =>
    (reservationId) {
  for (final charge in rentals.charges) {
    if (charge.reservationId != reservationId || !rentals.counts(charge)) continue;
    if (rentals.billedOn(charge.chargeId) case (:final invoice, line: _)) {
      final refused = demoRentalInvoiced(rentals, charge, id: invoice.id, number: invoice.number);
      throw demoBookingRefusal(
        message: refused.message,
        code: refused.code,
        details: refused.details,
        cause: refused,
      );
    }
    throw demoBookingRefusal(message: 'a rented booking keeps its place', code: DkCode.dkk46);
  }
};

/// The charges of the rentals of [key]'s space in [fixture]'s session.
DemoRentalCharges demoRentalCharges(DemoFixture fixture, DemoSpaceKey key) =>
    demoSpaceRentals(fixture, key).charges ?? DemoRentalCharges(_booksOf(fixture, key));

/// The charges of [key]'s space as far as its rentals were laid down; null before. A read that only passes by, as a ledger,
/// asks this one: laying the rentals down books places, which a read must not do.
DemoRentalCharges? demoRentalChargesMade(DemoFixture fixture, DemoSpaceKey key) => _made[fixture]?[key]?.charges;

/// What the billing customer [customerId] of the space [workspaceId] rents there, as the server tells a linked business: of
/// every booking that is not cancelled its place, its times and what was charged, the latest first.
List<LinkedRental> demoLinkedRentals(DemoFixture fixture, String workspaceId, String customerId) {
  final key = DemoSpaceKey.of(workspaceId);
  final charges = demoRentalCharges(fixture, key).charges;
  final plan = fixture.space(key).floorPlan;
  final booked = [
    for (final r in fixture.spaceReservations.at(key).reservations)
      if (r.workspaceId == workspaceId && r.memberId == customerId && r.status != ReservationStatus.cancelled) r,
  ]..sort((a, b) => a.startsAt == b.startsAt ? a.id.compareTo(b.id) : b.startsAt.compareTo(a.startsAt));
  return [
    for (final r in booked)
      LinkedRental(
        place: _pathOf(plan, r),
        from: r.startsAt,
        until: r.endsAt,
        chargeCents: charges.where((c) => c.reservationId == r.id).firstOrNull?.quote.amountMinor,
        currency: key.currency,
      ),
  ];
}

/// The place of [r] from its floor down, as another business reads it. A seat is a letter by its position at the table,
/// never its own name: that may name a person.
String _pathOf(FakeFloorPlanRepository plan, Reservation r) {
  final chain = _chainOf(plan, seat: r.seatId, desk: r.deskId, office: r.officeId, level: r.levelId);
  final desk = plan.desks.where((d) => chain.contains(d.id)).firstOrNull;
  final seats = plan.seats.where((s) => s.deskId == desk?.id).toList()
    ..sort((a, b) => a.y != b.y ? a.y.compareTo(b.y) : a.x != b.x ? a.x.compareTo(b.x) : a.id.compareTo(b.id));
  final before = seats.takeWhile((s) => s.id != r.seatId).length;
  return [
    for (final l in plan.levels) if (chain.contains(l.id)) l.name,
    for (final o in plan.offices) if (chain.contains(o.id)) o.name,
    ?desk?.name,
    if (r.seatId != null) 'Seat ${String.fromCharCode('A'.codeUnitAt(0) + before)}',
  ].where((name) => name.isNotEmpty).join(' · ');
}

/// The number of the invoice the rent of [reservationId] stands on in the space [workspaceId]; null when it is on none.
Future<String?> demoRentInvoiceOf(DemoFixture fixture, String workspaceId, String reservationId) async {
  for (final key in DemoSpaceKey.values) {
    final rents = await demoRentalChargesMade(fixture, key)?.onInvoice(workspaceId, reservationIds: [reservationId]);
    if (rents != null && rents.isNotEmpty) return rents.first.invoiceNumber;
  }
  return null;
}

/// The rentals of [key]'s space in [fixture]'s session.
FakeRentalSeriesRepository demoSpaceRentals(DemoFixture fixture, DemoSpaceKey key) =>
    (_made[fixture] ??= {}).putIfAbsent(key, () {
      final bookings = fixture.spaceReservations.at(key);
      bool rents(String workspaceId, String customerId) => _rents(fixture, key, workspaceId, customerId);
      bookings.refuseCancel = _refuseCancelOf(fixture, key);
      final rentals = (key == DemoSpaceKey.home
          ? _HomeRentals(
              fixture,
              book: bookings.rentPlace,
              knowsCustomer: rents,
              refuse: _refusalsOf(fixture, key),
              location: _location,
              space: (taken: _bookedIn(fixture, key), vatPercent: () => _vatOf(fixture, key)),
            )
          : FakeRentalSeriesRepository(
              book: bookings.rentPlace,
              knowsCustomer: rents,
              refuse: _refusalsOf(fixture, key),
              location: _location,
              space: (taken: _bookedIn(fixture, key), vatPercent: () => _vatOf(fixture, key)),
            ))
        ..charges = DemoRentalCharges(_booksOf(fixture, key));
      if (rentals.charges case final charges?) {
        bookings.refuseMove = _refuseMoveOf(charges);
      }
      if (key == DemoSpaceKey.home) {
        rentals.seedOneOfEachKind(
          key.id,
          fixture.seededAt,
          customerId: 'demo-customer-lumi',
          places: (
            level: DemoSpace.firstFloor,
            office: DemoSpace.studio,
            desk: DemoSpace.teamDesk,
            seats: DemoSpace.studioSeats,
          ),
          taken: _bookedIn(fixture, key),
          lay: (id, place, startsAt, endsAt) => layRentalBooking(
            fixture,
            id,
            place,
            customerId: 'demo-customer-lumi',
            held: (startsAt: startsAt, endsAt: endsAt),
          ),
        );
        layPastRentals(fixture, rentals, customerId: 'demo-customer-lumi');
        layLinkedCustomerRentals(fixture, rentals, customerId: demoKesslerCustomerId);
      }
      if (key.id == demoStudioSpaceId) {
        // the rooms the studio hires out to the practitioners who give their own classes there
        rentals.prices.addAll([
          for (final line in demoStudioRates.followedBy(_studioMemberRates)) (workspaceId: key.id, line: line),
        ]);
      }
      return rentals;
    });

/// Only the reference space has a mapped multi-floor rental business.
class _HomeRentals extends FakeRentalSeriesRepository implements SiteRentalRepository {
  _HomeRentals(this.fixture, {super.book, super.knowsCustomer, super.refuse, super.location, super.space}) {
    for (final level in fixture.floorPlan.levels) {
      if (level.workspaceId != demoFirstSpaceId || level.id == DemoSpace.firstFloor) continue;
      prices.add((
        workspaceId: demoFirstSpaceId,
        line: PriceRuleLine(
          id: 'day-${level.id}',
          place: (kind: RentalPlaceKind.level, id: level.id),
          unit: PriceUnit.day,
          priceMinor: 40000,
        ),
      ));
    }
  }

  final DemoFixture fixture;
  final _completed = <String, SiteRental>{};

  /// The reservations each site rental made, by its request: a retry is answered with the same ones.
  final _reservationsOf = <String, List<String>>{};

  @override
  Future<List<String>> rentSite(SiteRental ask) async {
    final targets = await fixture.floorPlan.fetchTargetLevels(ask.workspaceId);
    final quotes = <String, RentalQuote>{};
    for (final id in ask.prices.keys) {
      final result = await quote(ask.workspaceId, (kind: RentalPlaceKind.level, id: id), ask.from, ask.to);
      if (result != null) quotes[id] = result;
    }
    // No yield below this point. A retry or competing request sees the entire
    // batch, and even a refusal on the last floor leaves no earlier booking.
    final site = _siteOf(ask);
    if (_completed[ask.requestId] case final previous?) {
      if (_sameAsk(previous, ask)) return _reservationsOf[ask.requestId]!;
      throw rentalRequestUsed;
    }
    final floors = _floorsOf(ask, site);
    for (final id in floors) {
      _refuseFloor(ask, id, quotes[id]?.amountMinor, targets);
    }
    final bookings = _book(ask, floors);
    _record(ask, bookings, quotes);
    return _reservationsOf[ask.requestId] = [...bookings.values];
  }

  /// Whether [b] asks exactly what [a] asked: the same request id again is answered, never booked twice.
  static bool _sameAsk(SiteRental a, SiteRental b) =>
      a.customerId == b.customerId &&
      a.siteId == b.siteId &&
      a.workspaceId == b.workspaceId &&
      a.from == b.from &&
      a.to == b.to &&
      a.prices.length == b.prices.length &&
      a.prices.entries.every((e) => b.prices[e.key] == e.value);

  /// The site [ask] rents; refused as the server does when the range, the prices or the site are none.
  ({String id, bool isDefault}) _siteOf(SiteRental ask) {
    final site = fixture.workspaces.sites
        .where((s) => s.id == ask.siteId && s.workspaceId == ask.workspaceId)
        .firstOrNull;
    if (ask.workspaceId != demoFirstSpaceId || site == null || !ask.to.isAfter(ask.from) || ask.prices.isEmpty) {
      throw siteRentalInvalid;
    }
    return (id: site.id, isDefault: site.isDefault);
  }

  /// The floors of [site], which are those [ask] was priced for, once the customer is a live one.
  Set<String> _floorsOf(SiteRental ask, ({String id, bool isDefault}) site) {
    final floors = {
      for (final level in fixture.floorPlan.levels)
        if (level.workspaceId == ask.workspaceId &&
            (level.siteId == site.id || (level.siteId == null && site.isDefault)))
          level.id,
    };
    if (floors.length != ask.prices.length || !floors.containsAll(ask.prices.keys)) {
      throw rentalSiteChanged;
    }
    if (knowsCustomer?.call(ask.workspaceId, ask.customerId) == false) {
      throw rentalCustomerUnknown;
    }
    return floors;
  }

  /// Refuses the rental for one floor, [id], in the server's order: its lease, its price ([amount], null for none), what
  /// is booked on it, and an amount that is not the one shown.
  void _refuseFloor(SiteRental ask, String id, int? amount, Map<String, String> targets) {
    refuse?.call((kind: RentalPlaceKind.level, id: id), ask.from, ask.to);
    if (amount == null) {
      throw rentalWithoutPrice;
    }
    if (fixture.reservations.reservations.any(
      (r) =>
          r.workspaceId == ask.workspaceId &&
          r.coversRange(ask.from, ask.to) &&
          (r.levelId ?? targets[r.officeId ?? r.deskId ?? r.seatId]) == id,
    )) {
      throw rentalPlaceTaken;
    }
    if (amount != ask.prices[id]) {
      throw rentalPriceChanged;
    }
  }

  /// Books every floor for the customer, or none: a refusal on one floor takes back the floors booked before it. The
  /// answer is each floor's booking.
  Map<String, String> _book(SiteRental ask, Set<String> floors) {
    final rows = fixture.reservations.reservations;
    final before = rows.length;
    final create = DemoReservationCreate(fixture.reservations);
    final bookings = <String, String>{};
    try {
      for (final id in floors) {
        bookings[id] = create.create((
          workspaceId: ask.workspaceId,
          levelId: id,
          officeId: null,
          deskId: null,
          seatId: null,
          startsAt: ask.from,
          endsAt: ask.to,
          requestId: null,
          checkIn: false,
        ), rentedFor: ask.customerId);
      }
      return bookings;
    } on Object catch (e, st) {
      TraceLogger.instance.log(
        TraceLevel.info,
        'demo',
        'site rental refused: the floors booked before it are taken back',
        error: e,
        stackTrace: st,
      );
      rows.removeRange(before, rows.length);
      rethrow;
    }
  }

  /// Records each floor's rental and its charge at the amount quoted, by its booking of [bookings], and the request as
  /// answered.
  void _record(SiteRental ask, Map<String, String> bookings, Map<String, RentalQuote> quotes) {
    for (final MapEntry(key: id, value: booking) in bookings.entries) {
      final quote = quotes[id]!;
      rentals.add((
        requestId: '${ask.requestId}/$id',
        customerId: ask.customerId,
        place: (kind: RentalPlaceKind.level, id: id),
        startsAt: ask.from,
        endsAt: ask.to,
        amountCents: quote.amountMinor,
      ));
      final floor = (
        requestId: '${ask.requestId}/$id',
        customerId: ask.customerId,
        place: (kind: RentalPlaceKind.level, id: id),
        startsAt: ask.from,
        endsAt: ask.to,
        unit: null,
        units: null,
      );
      charge(ask.workspaceId, floor, booking, ask.to, quote);
    }
    _completed[ask.requestId] = (
      workspaceId: ask.workspaceId,
      requestId: ask.requestId,
      siteId: ask.siteId,
      customerId: ask.customerId,
      from: ask.from,
      to: ask.to,
      prices: Map.of(ask.prices),
    );
  }
}
