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
}
