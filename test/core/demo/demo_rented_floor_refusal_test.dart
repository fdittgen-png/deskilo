// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers a rental as the server does: a place on the floor it rents next door is refused with the server's code
// and reason, a place without a price and an archived customer with theirs, and the same prices are found for every
// length. The server's rules are pgTAP 710 and 720.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/money/domain/room_level_kind.dart';
import 'package:deskilo/features/money/domain/room_rental.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _loft = (kind: RentalPlaceKind.office, id: 'demo-room-loft');
const _annexStudio = (kind: RentalPlaceKind.office, id: 'demo-room-studio');
const _annex = (kind: RentalPlaceKind.level, id: 'demo-level-annex');
const _studio = (kind: RentalPlaceKind.office, id: DemoSpace.studio);

void main() {
  late DemoFixture f;
  setUp(() => f = DemoFixture.build());

  /// Rents [place] for two hours on [day]: 'rented', or the code of the refusal with its reason.
  Future<String> rent(RentalPlace place, DateTime day, {String customer = 'demo-customer-lumi'}) async {
    try {
      await demoSpaceRentals(f, DemoSpaceKey.home).rent(DemoSpaceKey.home.id, (
        requestId: '${place.id}-$day-$customer',
        customerId: customer,
        place: place,
        startsAt: day.add(const Duration(hours: 9)),
        endsAt: day.add(const Duration(hours: 11)),
        unit: null,
        units: null,
      ));
      return 'rented';
    } on PostgrestException catch (e) {
      final details = e.details;
      final reason = details is String && details.startsWith('{') ? (jsonDecode(details) as Map)['reason'] : null;
      return [e.code, ?reason].join(' ');
    }
  }

  test('a rented floor refuses with the server\'s code and the rule that refused', () async {
    final year = f.seededAt.year;
    final day = DateTime.utc(year, 12, 30);
    expect(await rent(_annex, day), '${DkCode.dkk48} whole_level');
    expect(await rent(_loft, day), '${DkCode.dkk48} not_leased');
    expect(await rent(_annexStudio, DateTime.utc(year - 1, 12, 30)), '${DkCode.dkk48} not_yet_available');
    expect(await rent(_annexStudio, DateTime.utc(year + 1, 1, 2)), '${DkCode.dkk48} no_longer_available');
    expect(await rent(_annexStudio, day), '${DkCode.dkk48} not_open_to_customer');
  });

  test('a room opened to customers is rented to one, inside the lease only; closed again, it is refused as before', () async {
    final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
    final rooms = f.stores.at(DemoSpaceKey.home).figures.contracts.rooms;
    final year = f.seededAt.year;
    final day = DateTime.utc(year, 12, 30);
    await rentals.setLines(DemoSpaceKey.home.id, _annexStudio, [
      const PriceRuleLine(place: _annexStudio, unit: PriceUnit.hour, priceMinor: 1000),
    ]);

    /// Saves the studio's lease with only the switch and the status said anew; null leaves the switch out.
    Future<void> lease({bool? open, RoomRentalStatus status = RoomRentalStatus.active}) async {
      final now = rooms.rentals.singleWhere((r) => r.officeId == _annexStudio.id);
      await rooms.saveRental(
        DemoSpaceKey.home.id,
        RoomRentalCommand(
          officeId: now.officeId,
          supplierId: now.supplierId,
          availableFrom: now.availableFrom,
          availableUntil: now.availableUntil,
          status: status,
          revision: now.revision,
          audienceAll: now.audienceAll,
          openToCustomers: open,
        ),
      );
    }

    await lease(open: true);
    expect(await rent(_annexStudio, day), 'rented');
    expect(rentals.rentals.last.amountCents, 2000);
    expect(await rent(_annexStudio, DateTime.utc(year - 1, 12, 30)), '${DkCode.dkk48} not_yet_available');
    expect(await rent(_annexStudio, DateTime.utc(year + 1, 1, 2)), '${DkCode.dkk48} no_longer_available');
    expect(await rent(_annex, day), '${DkCode.dkk48} whole_level');
    await lease(open: true, status: RoomRentalStatus.draft);
    expect(await rent(_annexStudio, DateTime.utc(year, 12, 29)), '${DkCode.dkk48} not_leased');
    await lease();
    expect(await rent(_annexStudio, DateTime.utc(year, 12, 29)), 'rented', reason: 'not said, not changed');
    await lease(open: false);
    expect(await rent(_annexStudio, DateTime.utc(year, 12, 28)), '${DkCode.dkk48} not_open_to_customer');
  });

  test('a room of the business\'s own floor is refused for its missing price, then rented once it has one', () async {
    final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
    final rooms = f.stores.at(DemoSpaceKey.home).figures.contracts.rooms;
    // the loft alone: the floor is the business's own once no lease is recorded on it
    rooms.rentals.clear();
    await rooms.setLevelKind(DemoSpaceKey.home.id, _annex.id, LevelKind.own);
    final day = DateTime.utc(f.seededAt.year + 1, 6, 2);
    expect(await rent(_loft, day), DkCode.dkk38);
    await rentals.setLines(DemoSpaceKey.home.id, _loft, [
      const PriceRuleLine(place: _loft, unit: PriceUnit.hour, priceMinor: 2400),
    ]);
    expect(await rent(_loft, day), 'rented');
    expect(rentals.rentals.last.amountCents, 4800);
    expect(await rent(_loft, day, customer: 'nobody'), DkCode.dkk39);
  });

  test('a place booked at that time is refused as taken', () async {
    final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
    for (var i = 0; i < 20 && rentals.rentals.length < 4; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    final taken = rentals.rentals.firstWhere((r) => r.place == _studio);
    await expectLater(
      rentals.rent(DemoSpaceKey.home.id, (
        requestId: 'again',
        customerId: 'demo-customer-lumi',
        place: _studio,
        startsAt: taken.startsAt,
        endsAt: taken.endsAt,
        unit: null,
        units: null,
      )),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', PgCode.exclusionViolation)),
    );
  });

  group('a whole site', () {
    late SiteRentalRepository rentals;
    late SiteRental ask;

    /// The rental of the annex's site in [on]: every floor at €400 the day, eight hours on a day nothing is booked.
    Future<SiteRental> priced(DemoFixture on) async {
      final home = demoSpaceRentals(on, DemoSpaceKey.home);
      for (var i = 0; i < 20 && home.rentals.length < 4; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final levels = on.floorPlan.levels.where((l) => l.workspaceId == DemoSpaceKey.home.id).toList();
      final sites = on.workspaces.sites.where((s) => s.workspaceId == DemoSpaceKey.home.id);
      final annex = levels.firstWhere((l) => l.id == _annex.id);
      final site = sites.firstWhere((s) => annex.siteId == null ? s.isDefault : s.id == annex.siteId);
      final prices = {
        for (final l in levels)
          if (l.siteId == site.id || (l.siteId == null && site.isDefault)) l.id: 40000,
      };
      for (final id in prices.keys) {
        final floor = (kind: RentalPlaceKind.level, id: id);
        await home.setLines(DemoSpaceKey.home.id, floor, [
          PriceRuleLine(place: floor, unit: PriceUnit.day, priceMinor: 40000),
        ]);
      }
      final from = DateTime.utc(on.seededAt.year + 1, 6, 2, 9);
      return (
        workspaceId: DemoSpaceKey.home.id,
        requestId: 'site-1',
        customerId: 'demo-customer-lumi',
        siteId: site.id,
        from: from,
        to: from.add(const Duration(hours: 8)),
        prices: prices,
      );
    }

    setUp(() async {
      rentals = demoSpaceRentals(f, DemoSpaceKey.home) as SiteRentalRepository;
      ask = await priced(f);
      // every floor is the business's own, so the site can be rented whole
      final rooms = f.stores.at(DemoSpaceKey.home).figures.contracts.rooms;
      rooms.rentals.clear();
      await rooms.setLevelKind(DemoSpaceKey.home.id, _annex.id, LevelKind.own);
    });

    /// Rents the site as [ask] with what is changed: 'rented', or the code and the words of the refusal.
    Future<String> rentSite({String? request, String? customer, DateTime? to, Map<String, int>? prices}) async {
      try {
        await rentals.rentSite((
          workspaceId: ask.workspaceId,
          requestId: request ?? ask.requestId,
          customerId: customer ?? ask.customerId,
          siteId: ask.siteId,
          from: ask.from,
          to: to ?? ask.to,
          prices: prices ?? ask.prices,
        ));
        return 'rented';
      } on PostgrestException catch (e) {
        return '${e.code} ${e.message}';
      }
    }

    test('is refused with the server\'s codes and words, and books nothing then', () async {
      final before = f.reservations.reservations.length;
      final floor = ask.prices.keys.first;
      expect(await rentSite(to: ask.from), '${DkCode.dkk41} invalid rental');
      expect(await rentSite(prices: const {}), '${DkCode.dkk41} invalid rental');
      expect(await rentSite(prices: {...ask.prices, 'gone': 1}), '${DkCode.dkk41} site changed');
      expect(await rentSite(customer: 'nobody'), startsWith(DkCode.dkk39));
      expect(await rentSite(prices: {...ask.prices, floor: 1}), '${DkCode.dkk38} price changed');
      await demoSpaceRentals(f, DemoSpaceKey.home).setLines(ask.workspaceId, (kind: RentalPlaceKind.level, id: floor), const []);
      expect(await rentSite(), '${DkCode.dkk38} the place has no rental price for this length');
      expect(f.reservations.reservations.length, before);
    });

    test('is rented once: the same request is answered, another content or another rental refused', () async {
      expect(await rentSite(), 'rented');
      final booked = f.reservations.reservations.length;
      expect(await rentSite(), 'rented');
      expect(f.reservations.reservations.length, booked);
      expect(await rentSite(to: ask.to.add(const Duration(hours: 1))), startsWith(DkCode.dkg30));
      expect(await rentSite(request: 'site-2'), startsWith(PgCode.exclusionViolation));
    });

    test('with a floor rented next door is refused by that floor\'s rule', () async {
      final fresh = DemoFixture.build();
      final other = demoSpaceRentals(fresh, DemoSpaceKey.home) as SiteRentalRepository;
      final whole = await priced(fresh);
      await expectLater(
        other.rentSite(whole),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkk48)),
      );
    });
  });
}
