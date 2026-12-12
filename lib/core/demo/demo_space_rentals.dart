// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the Demo's rentals, one store per space, built when first read and kept for the session. In Pézenas
// one place of each kind has its rate card and is rented to the billing customer Atelier Lumi, booked in the space's
// reservations for the customer, so the plan and the calendars read it as taken.
import 'package:timezone/timezone.dart' as tz;

import '../../features/money/domain/space_rental.dart';
import 'data/reservations/demo_reservation_create.dart';
import 'data/space_rental_repository.dart';
import 'demo_fixture.dart';
import 'demo_space_ids.dart';
import 'demo_spaces.dart';
import 'seed/demo_space_seed.dart';

/// The time zone the Demo's home space counts its rental units in.
const _timezone = 'Europe/Paris';

final _made = Expando<Map<DemoSpaceKey, FakeSpaceRentalRepository>>('demo rentals');

/// The rentals of [key]'s space in [fixture]'s session.
FakeSpaceRentalRepository demoSpaceRentals(DemoFixture fixture, DemoSpaceKey key) =>
    (_made[fixture] ??= {}).putIfAbsent(key, () {
      final bookings = fixture.spaceReservations.at(key);
      final rentals = key == DemoSpaceKey.home
          ? _HomeRentals(fixture, book: bookings.rentPlace, location: tz.timeZoneDatabase.locations[_timezone])
          : FakeSpaceRentalRepository(book: bookings.rentPlace, location: tz.timeZoneDatabase.locations[_timezone]);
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
        );
      }
      return rentals;
    });

/// Only the reference space has a mapped multi-floor rental business.
class _HomeRentals extends FakeSpaceRentalRepository implements SiteRentalRepository {
  _HomeRentals(this.fixture, {super.book, super.location}) {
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

  @override
  Future<void> rentSite(SiteRental ask) async {
    final plan = fixture.floorPlan;
    final targets = await plan.fetchTargetLevels(ask.workspaceId);
    final amounts = <String, int>{};
    for (final id in ask.prices.keys) {
      final result = await quote(ask.workspaceId, (kind: RentalPlaceKind.level, id: id), ask.from, ask.to);
      if (result != null) amounts[id] = result.amountMinor;
    }
    // No yield below this point. A retry or competing request sees the entire
    // batch, and even a refusal on the last floor leaves no earlier booking.
    if (_completed[ask.requestId] case final previous?) {
      if (previous.customerId != ask.customerId ||
          previous.siteId != ask.siteId ||
          previous.workspaceId != ask.workspaceId ||
          previous.from != ask.from ||
          previous.to != ask.to ||
          previous.prices.length != ask.prices.length ||
          previous.prices.entries.any((e) => ask.prices[e.key] != e.value)) {
        throw StateError('Request already used');
      }
      return;
    }
    final site = fixture.workspaces.sites
        .where((s) => s.id == ask.siteId && s.workspaceId == ask.workspaceId)
        .firstOrNull;
    if (ask.workspaceId != demoFirstSpaceId ||
        site == null ||
        !ask.to.isAfter(ask.from) ||
        !fixture.stores
            .at(DemoSpaceKey.home)
            .billingCustomers
            .of(ask.workspaceId)
            .any((p) => p.subjectId == ask.customerId && !p.archived)) {
      throw StateError('Invalid rental');
    }
    final floors = {
      for (final level in plan.levels)
        if (level.workspaceId == ask.workspaceId &&
            (level.siteId == site.id || (level.siteId == null && site.isDefault)))
          level.id,
    };
    if (floors.isEmpty ||
        floors.length != ask.prices.length ||
        floors.any((id) => !amounts.containsKey(id) || amounts[id] != ask.prices[id])) {
      throw StateError('DKK38: check the rental prices');
    }
    final book = fixture.reservations;
    final rows = book.reservations;
    if (rows.any(
      (r) =>
          r.workspaceId == ask.workspaceId &&
          r.coversRange(ask.from, ask.to) &&
          floors.contains(r.levelId ?? targets[r.officeId ?? r.deskId ?? r.seatId]),
    )) {
      throw StateError('conflict');
    }
    final before = rows.length;
    final create = DemoReservationCreate(book);
    try {
      for (final id in floors) {
        create.create((
          workspaceId: ask.workspaceId,
          levelId: id,
          officeId: null,
          deskId: null,
          seatId: null,
          startsAt: ask.from,
          endsAt: ask.to,
          requestId: null,
          checkIn: false,
        ));
        rows.last = rows.last.copyWith(memberId: ask.customerId);
      }
    } catch (_) {
      rows.removeRange(before, rows.length);
      rethrow;
    }
    for (final id in floors) {
      rentals.add((
        requestId: '${ask.requestId}/$id',
        customerId: ask.customerId,
        place: (kind: RentalPlaceKind.level, id: id),
        startsAt: ask.from,
        endsAt: ask.to,
        amountCents: amounts[id]!,
      ));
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
