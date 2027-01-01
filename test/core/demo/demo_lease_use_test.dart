// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the places of the Demo's lease are used and what ends with them, out of the Demo's own stores and by the rules of the
// server (supabase/tests/database/1447_lease_places_use.sql): classes, class rooms and bookings of a week, what is lost after an
// end and what another place or lease still covers, and a floor that stays where it is while two leases would cover it.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart' show demoRoomsReservedOf;
import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart' show DemoSpace;
import 'package:deskilo/features/money/domain/lease_places.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';

void main() {
  late DemoFixture fixture;
  late FakePremisesLeaseRepository leases;
  late DateTime today;
  var requests = 0;

  setUp(() {
    fixture = DemoFixture.build();
    leases = fixture.stores.at(DemoSpaceKey.home).figures.contracts.lease;
    final now = fixture.seededAt;
    today = DateTime(now.year, now.month, now.day);
  });

  DateTime inDays(int days) => DateTime(today.year, today.month, today.day + days);
  LeasePlace room(String id, {DateTime? from, DateTime? to, String kind = 'office'}) =>
      LeasePlace(kind: kind, id: id, from: from, to: to);

  /// The lease the Demo starts with, as it stands.
  PremisesLease first() => leases.leases.firstWhere((l) => l.id == 'demo-lease-premises');

  /// The first lease saved with other [places].
  Future<PremisesLease> covering(List<LeasePlace> places) => leases.saveLease(
    _ws,
    LeaseDraft(
      leaseId: first().id,
      revision: first().revision,
      supplierId: first().supplierId,
      premises: first().premises,
      startsOn: first().startsOn,
      places: places,
      requestId: 'save-${requests++}',
    ),
  );

  /// Another lease on [places] from [starts] on, a draft unless it [runs].
  Future<PremisesLease> another(List<LeasePlace> places, DateTime starts, {bool runs = true}) async {
    final draft = await leases.saveLease(
      _ws,
      LeaseDraft(
        supplierId: 'demo-supplier-landlord',
        premises: '9 rue Saint-Jean',
        startsOn: starts,
        places: places,
        requestId: 'other-${requests++}',
      ),
    );
    if (!runs) return draft;
    return leases.addTerm(
      _ws,
      LeaseTermCommand(
        leaseId: draft.id,
        revision: draft.revision,
        kind: LeaseTermKind.rent,
        amountCents: 100000,
        effectiveFrom: starts,
        requestId: 'rent-${requests++}',
      ),
    );
  }

  /// Ends the first lease on [end].
  Future<LeaseAfter> notice(DateTime end) async => (await leases.giveNotice(
    _ws,
    LeaseNoticeCommand(
      leaseId: first().id,
      revision: first().revision,
      givenOn: today,
      effectiveEnd: end,
      reason: 'We move',
      requestId: 'notice-${requests++}',
    ),
  )).after!;

  Future<LeaseUse> week([DateTime? on]) => leases.placesUse(_ws, first().id, on: on ?? today);
  LeasePlaceUse placeOf(LeaseUse use, String id) => use.places.firstWhere((p) => p.id == id);

  test('the week shows the classes and the class room of the studio, the bookings of the open room, and no name', () async {
    final use = await week();
    final studio = placeOf(use, DemoSpace.studio);
    expect(studio.rooms, ['Studio Lumière']);
    expect(studio.classes, isNotEmpty);
    expect(studio.classes.map((c) => c.title), contains('Yoga flow'));
    expect({for (final c in studio.classes) (c.room, c.place)}, {('Studio Lumière', 'Studio')});
    for (final c in studio.classes) {
      expect(c.startsAt.isBefore(use.to.add(const Duration(days: 1))) && c.endsAt.isAfter(use.from.subtract(const Duration(days: 1))), isTrue);
      expect(c.title, isNot(contains('Morel')));
    }
    expect(placeOf(use, DemoSpace.mainRoom).bookings, isNotEmpty);
    expect(placeOf(use, DemoSpace.mainRoom).rooms, isEmpty);
    // the open room has seats, the meeting room is booked as a whole
    expect(use.places.every((p) => p.bookable), isTrue);
  });

  test('the reservation of a class room is a booking of its place, and a cancelled one is none', () async {
    final before = placeOf(await week(), DemoSpace.studio).bookingsTotal;
    RoomHoldDetails held(String id, RoomReservationState state) => RoomHoldDetails(
      reservationId: id,
      state: state,
      purpose: RoomPurpose.business,
      startsAt: DateTime(today.year, today.month, today.day, 6).toUtc(),
      endsAt: DateTime(today.year, today.month, today.day, 7).toUtc(),
      practitioner: 'Inès Morel',
    );
    demoRoomsReservedOf(fixture.money).kept.addAll([
      (workspaceId: _ws, roomId: 'demo-class-room-studio', details: held('kept', RoomReservationState.reserved)),
      (workspaceId: _ws, roomId: 'demo-class-room-studio', details: held('off', RoomReservationState.cancelled)),
      (workspaceId: _ws, roomId: 'demo-room-cabin', details: held('cabin', RoomReservationState.reserved)),
    ]);
    final studio = placeOf(await week(), DemoSpace.studio);
    expect(studio.bookingsTotal, before + 1);
    expect(studio.bookings.map((b) => b.title + b.room).toSet(), {''});
  });

  test('a class room moved to another place is found there', () async {
    demoClassesOf(fixture.money).roomsKept = () async => const [
      SessionRoom(id: 'demo-class-room-studio', name: 'Studio Lumière', place: (kind: 'office', id: DemoSpace.meetingRoom)),
    ];
    final use = await week();
    expect(placeOf(use, DemoSpace.studio).rooms, isEmpty);
    expect(placeOf(use, DemoSpace.meetingRoom).rooms, ['Studio Lumière']);
    expect(placeOf(use, DemoSpace.meetingRoom).classes, isNotEmpty);
  });

  test('a notice lists each weekly class once from its first day after the end, and the classes already planned', () async {
    final end = inDays(3);
    final after = await notice(end);
    final slots = [for (final w in after.weekly) '${w.title} ${w.from.weekday} ${w.start.hour}:${w.start.minute}'];
    expect(slots, isNotEmpty);
    // the weekly Pilates is given in the cabin, which stands on no place of the plan
    expect(after.weekly.map((w) => w.title), isNot(contains('Pilates')));
    expect(slots.toSet().length, slots.length);
    for (final w in after.weekly) {
      expect(w.from.isAfter(end), isTrue);
      expect(calendarDaysUntil(end, w.from), lessThanOrEqualTo(14));
      expect((w.room, w.place), ('Studio Lumière', 'Studio'));
    }
    expect(after.classes, isNotEmpty);
    expect(after.classes.every((c) => c.startsAt.isAfter(end)), isTrue);
    // the same list can be read again
    final again = (await week()).after;
    expect(again.weeklyTotal, after.weeklyTotal);
    expect(again.classesTotal, after.classesTotal);
    expect(again.bookingsTotal, after.bookingsTotal);
  });

  test('what is over is not listed when the last day has passed', () async {
    final after = await notice(inDays(-10));
    final now = fixture.seededAt;
    expect([...after.classes, ...after.bookings].every((s) => s.endsAt.isAfter(now)), isTrue);
    expect(after.weekly.every((w) => !w.from.isBefore(today)), isTrue);
  });

  test('a room that leaves with its floor taken in the day after lists nothing, and without the floor what stands there', () async {
    final kept = [room(DemoSpace.mainRoom), room(DemoSpace.meetingRoom, to: today), room(DemoSpace.studio, to: today)];
    final swapped = await covering([...kept, room(DemoSpace.firstFloor, kind: 'level', from: inDays(1))]);
    expect(swapped.after, isNotNull);
    expect(swapped.after!.isEmpty, isTrue);
    final gone = await covering(kept);
    expect(gone.after!.weekly, isNotEmpty);
  });

  test('a room taken off a lease at once lists its classes', () async {
    final after = (await covering([room(DemoSpace.mainRoom), room(DemoSpace.meetingRoom)])).after!;
    expect(after.weekly, isNotEmpty);
    expect(after.classes, isNotEmpty);
    expect({for (final c in after.classes) c.place}, {'Studio'});
  });

  test('another running lease takes a place over; a draft takes nothing over', () async {
    final end = inDays(3);
    expect((await notice(end)).weekly, isNotEmpty);
    final floor = room(DemoSpace.firstFloor, kind: 'level');
    await another([floor], inDays(4), runs: false);
    expect((await week()).after.weekly, isNotEmpty);
    await another([floor], inDays(4));
    final after = (await week()).after;
    expect(after.weekly, isEmpty);
    expect(after.classes, isEmpty);
    expect(after.bookings.map((b) => b.place), isNot(contains('Studio')));
  });

  test('a lease that takes over later than the day after leaves the days between uncovered', () async {
    await notice(inDays(3));
    await another([room(DemoSpace.studio)], inDays(30));
    final after = (await week()).after;
    expect(after.weekly, isNotEmpty);
    expect(after.classes.every((c) => c.startsAt.isBefore(inDays(30))), isTrue);
  });

  test('while classes are off the lease tells of none, and while places are not booked of no booking', () async {
    fixture.workspaces.workspaces[0] = fixture.workspaces.workspaces.first.copyWith(
      featureFlags: {...fixture.workspaces.workspaces.first.featureFlags, 'sessions': false, 'placeBooking': false},
    );
    final use = await week();
    expect(use.places.every((p) => p.unused && p.rooms.isEmpty && !p.bookable), isTrue);
    expect((await notice(inDays(3))).isEmpty, isTrue);
  });

  group('a floor and its site', () {
    /// What the refusal of [move] says.
    Future<Map<String, Object?>> refusal(Future<void> Function() move) async {
      try {
        await move();
      } on PostgrestException catch (e) {
        expect(e.code, DkCode.dkg11);
        return jsonDecode('${e.details}') as Map<String, Object?>;
      }
      fail('the floor moved');
    }

    String? siteOf(String level) => fixture.floorPlan.levels.firstWhere((l) => l.id == level).siteId;

    setUp(() => fixture.space(DemoSpaceKey.home));

    test('stays where it is when another running lease covers the other site, and says which', () async {
      final had = siteOf(DemoSpace.firstFloor);
      final lease = await another([room('demo-site-garage', kind: 'site')], today, runs: false);
      // a draft holds no floor back
      await fixture.floorPlan.setLevelSite(DemoSpace.firstFloor, 'demo-site-garage');
      await fixture.floorPlan.setLevelSite(DemoSpace.firstFloor, had);
      await leases.addTerm(
        _ws,
        LeaseTermCommand(
          leaseId: lease.id,
          revision: lease.revision,
          kind: LeaseTermKind.rent,
          amountCents: 1,
          effectiveFrom: today,
          requestId: 'runs',
        ),
      );
      final said = await refusal(() => fixture.floorPlan.setLevelSite(DemoSpace.firstFloor, 'demo-site-garage'));
      expect(leasePlaceRefusal(said)?.problem, LeasePlaceProblem.covered);
      expect(leasePlaceRefusal(said)?.other, 'Garage Saint-Jean');
      expect(siteOf(DemoSpace.firstFloor), had);
    });

    test('is told without the lease to whoever may not read the leases', () async {
      await another([room('demo-site-garage', kind: 'site')], today);
      final me = fixture.workspaces.myMember;
      fixture.workspaces.myMember = me.copyWith(isOwner: false, isAdmin: false);
      final said = await refusal(() => fixture.floorPlan.setLevelSite(DemoSpace.firstFloor, 'demo-site-garage'));
      expect(said, {'field': 'site_id', 'reason': 'covered'});
    });

    test('keeps a site that would leave it to one a lease covers; without the lease it goes to the default site', () async {
      await covering([room('demo-site-studio', kind: 'site')]);
      final garage = await another([room('demo-level-parking', kind: 'level')], today);
      final said = await refusal(() => fixture.workspaces.deleteSite('demo-site-garage'));
      expect(said['reason'], 'covered');
      expect(fixture.workspaces.sitesOf(_ws).map((s) => s.id), contains('demo-site-garage'));
      expect(siteOf('demo-level-parking'), 'demo-site-garage');
      leases.leases.removeWhere((l) => l.id == garage.id);
      await fixture.workspaces.deleteSite('demo-site-garage');
      expect(fixture.workspaces.sitesOf(_ws).map((s) => s.id), isNot(contains('demo-site-garage')));
      expect(siteOf('demo-level-parking'), isNull);
    });
  });
}

/// The days from [from] to [to].
int calendarDaysUntil(DateTime from, DateTime to) => to.difference(from).inDays;
