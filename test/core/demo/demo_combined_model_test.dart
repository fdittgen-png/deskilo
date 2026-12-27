// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 6 -- the Demo walks one person in several roles and one space in several uses, each combination by name:
//   * a member who supplies: Bruno Kessler (member-2) sells the Pézenas studio its mats, his supplier record linked to
//     him and, confirmed, to his own business Kessler Conseil;
//   * a member who teaches as a freelancer: Bruno also teaches the practice's weekly workshop, his teacher record linked
//     to Kessler Conseil, which reads the classes he held;
//   * a class room shared with coworking: Studio Lumière is the Studio office of the floor plan, so its classes hold the
//     office, its table and its seats;
//   * a space rented out: the Studio has its prices and is rented to a billing customer;
//   * the setup guide reads all of it as done in Pézenas.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_party_link_seed.dart';
import 'package:deskilo/core/demo/seed/demo_party_seed.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DemoFixture f;
  setUp(() => f = DemoFixture.build());

  test('a member who supplies: Bruno is the mats supplier, linked to him and to his business', () async {
    final suppliers = demoSuppliersWithParties(const []);
    final members = await suppliers.fetchPartyMembers(DemoSpaceKey.home.id);
    expect(
      members.map((m) => (m.supplierId, m.memberId)),
      contains(('demo-supplier-mats', 'member-2')),
    );
    final links = await demoPartyLinks(
      f,
      suppliers,
    ).linksOf(DemoSpaceKey.home.id, PartyLinkKind.supplier);
    expect(
      links.where(
        (l) =>
            l.subjectId == 'demo-supplier-mats' &&
            l.state == BillingPartyLinkState.confirmed,
      ),
      isNotEmpty,
    );
  });

  test('a member who teaches as a freelancer: his business reads the classes he held at the practice', () async {
    final links = demoPartyLinks(f, demoSuppliersWithParties(const []));
    final teacher =
        (await links.linksOf(DemoSpaceKey.practice.id, PartyLinkKind.teacher))
            .where(
              (l) =>
                  l.targetWorkspaceId == DemoSpaceKey.freelancer.id &&
                  l.state == BillingPartyLinkState.confirmed,
            )
            .single;
    expect(teacher.hoursShared, isTrue);
    expect(teacher.hoursMissing, isNull);
    final month = DateTime(f.seededAt.year, f.seededAt.month - 1);
    final read = await links.hoursOf(DemoSpaceKey.freelancer.id, DemoSpaceKey.practice.id, month, f.seededAt);
    expect({for (final c in read.single.classes) c.service}, {'Workshop'}, reason: 'the hours of one engagement');
    expect(
      {for (final c in links.classesOf(teacher.subjectId)) c.held.service},
      {'Workshop', 'Evening course'},
      reason: 'he teaches there under two',
    );
  });

  test(
    'a class room shared with coworking: Studio Lumière is the Studio office',
    () {
      final studio = demoSessionRooms[DemoSpaceKey.home.id]!.singleWhere(
        (r) => r.name == 'Studio Lumière',
      );
      expect(studio.place, (kind: 'office', id: DemoSpace.studio));
      expect(
        demoSessionSetupEvidence(
          DemoSpaceKey.home.id,
          f.seededAt,
        )['shared_room'],
        isTrue,
      );
    },
  );

  test(
    'a space rented out: the Studio is rented to a billing customer',
    () async {
      final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
      await Future<void>.delayed(
        Duration.zero,
      ); // the seed books the rental as the command does, a moment later
      expect(rentals.rentals, isNotEmpty);
    },
  );
}
