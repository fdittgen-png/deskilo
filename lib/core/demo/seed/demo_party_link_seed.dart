// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- the Demo's links of teachers and suppliers to the businesses they are (1108): Bruno Kessler, who
// sells the Atelier its mats, runs Kessler Conseil on DesKilo; the Atelier's supplier record is linked to it, confirmed.
// A link asked of a business tells its owner in the inbox, as the server does. The codes are the businesses' link
// codes, shared with the billing customers' links; the persona's rights and the notice are the freelancer seed's.
// #4690 step 4 -- Bruno Kessler also teaches a weekly workshop at the practice (Lindner Beratung); the practice links
// that teacher to Kessler Conseil and shares the classes held, which Kessler Conseil reads beside its customer Lindner.
import '../data/fake_party_links.dart';
import '../data/supplier_repository.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import 'demo_freelancer_notices.dart';
import 'demo_freelancer_seed.dart';
import 'demo_session_seed.dart' show demoSessionPractitioners;

/// The Demo's party links: one set, whichever space is open.
FakePartyLinkRepository demoPartyLinks(DemoFixture fixture, FakeSupplierRepository suppliers) =>
    _sessions[fixture] ??= _seed(fixture, suppliers);

final _sessions = Expando<FakePartyLinkRepository>('party links');

/// How many days before the Demo's day the Atelier asked Kessler Conseil, and how many days later it confirmed.
const _askedDaysAgo = 40, _answeredAfterDays = 1;

/// The practice's teacher Bruno Kessler and his workshop: Tuesdays from 14:00, two hours, over the last two months.
const _kesslerTeacherId = 'demo-practitioner-kessler', _workshop = 'Workshop', _workshopHour = 14, _workshopHours = 2;

FakePartyLinkRepository _seed(DemoFixture fixture, FakeSupplierRepository suppliers) {
  String notice(String linkId) => 'demo-party-link-notice-$linkId';
  String? nameOf(String id) =>
      [for (final p in demoSessionPractitioners.values.expand((all) => all)) if (p.id == id) p.displayName]
          .firstOrNull ??
      [for (final s in suppliers.suppliers) if (s.id == id) s.name].firstOrNull;
  final asked = fixture.seededAt.subtract(const Duration(days: _askedDaysAgo));
  final today = fixture.seededAt;
  return FakePartyLinkRepository(
      businesses: demoBusinessNames(fixture),
      useCode: demoBillingPartyLinks(fixture).useCode,
      clock: () => fixture.seededAt,
      // a teacher is asked for by who manages the services, a supplier by who manages the purchases
      mayManage: (workspaceId, kind) =>
          demoHoldsRight(fixture, workspaceId, kind.name == 'teacher' ? 'manageServices' : 'managePurchases'),
      isAdminOf: (workspaceId) => demoAdminOf(fixture, workspaceId),
      onRequested: (target, linkId) =>
          demoTellLinkAsked(fixture, target, notice(linkId), linkId, 'party_link_requested'),
      onEnded: (linkId) => demoEndLinkNotice(fixture, notice(linkId), 'ended'),
    )
    ..nameOf = nameOf
    ..subjectNames[_kesslerTeacherId] = 'Bruno Kessler'
    ..classesOf = ((id) => [
      if (id == _kesslerTeacherId)
        for (var d = DateTime(today.year, today.month - 1); d.isBefore(today); d = DateTime(d.year, d.month, d.day + 1))
          if (d.weekday == DateTime.tuesday)
            (
              day: d,
              startsAt: DateTime(d.year, d.month, d.day, _workshopHour),
              endsAt: DateTime(d.year, d.month, d.day, _workshopHour + _workshopHours),
              minutes: _workshopHours * 60,
              service: _workshop,
            ),
    ])
    ..seedConfirmed(
      host: demoPracticeSpaceId,
      kind: 'teacher',
      subjectId: _kesslerTeacherId,
      targetWorkspaceId: demoFreelancerSpaceId,
      on: (asked: asked, decided: asked.add(const Duration(days: _answeredAfterDays))),
      hoursShared: true,
    )
    ..seedConfirmed(
      host: 'ws-1',
      kind: 'supplier',
      subjectId: 'demo-supplier-mats',
      targetWorkspaceId: demoFreelancerSpaceId,
      on: (asked: asked, decided: asked.add(const Duration(days: _answeredAfterDays))),
    );
}
