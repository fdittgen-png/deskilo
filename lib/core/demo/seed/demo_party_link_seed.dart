// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- the Demo's links of teachers and suppliers to the businesses they are (1108): Bruno Kessler, who
// sells the Atelier its mats, runs Kessler Conseil on DesKilo; the Atelier's supplier record is linked to it, confirmed.
// A link asked of a business tells its owner in the inbox, as the server does. The codes are the businesses' link
// codes, shared with the billing customers' links; the persona's rights and the notice are the freelancer seed's.
// #4690 step 4 -- Bruno Kessler also teaches a weekly workshop at the practice (Lindner Beratung); the practice links
// that teacher to Kessler Conseil and shares the classes held, which Kessler Conseil reads beside its customer Lindner.
// He gives a course there under a second engagement, through another supplier: Kessler Conseil reads none of it.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier;

import '../data/fake_party_links.dart';
import '../data/supplier_repository.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import 'demo_course_features.dart' show PractitionerEngagement;
import 'demo_freelancer_notices.dart';
import 'demo_freelancer_seed.dart';
import 'demo_party_seed.dart' show demoMemberSupplierId;
import 'demo_session_seed.dart' show demoPractitionerEngagements, demoSessionPractitioners;

/// The Demo's party links: one set, whichever space is open.
FakePartyLinkRepository demoPartyLinks(DemoFixture fixture, FakeSupplierRepository suppliers) =>
    _sessions[fixture] ??= _seed(fixture, suppliers);

final _sessions = Expando<FakePartyLinkRepository>('party links');

/// The practice's teacher Bruno Kessler and his workshop: Tuesdays from 14:00, two hours, over the last two months.
const _kesslerTeacherId = 'demo-practitioner-kessler', _workshop = 'Workshop', _workshopHour = 14, _workshopHours = 2;

/// His second engagement at the practice: a course on Thursdays, through a supplier that is no business on DesKilo.
const _otherSupplierId = 'practice-supplier-academy', _course = 'Evening course';

/// Kessler Conseil as the practice's supplier: what the business prints about itself, linked to it.
Supplier demoPracticeKesslerSupplier() => _kesslerAs('practice-supplier-kessler', number: '1');

/// Kessler Conseil as a supplier of the Épicerie du Marché, linked to it.
Supplier demoShopKesslerSupplier() => _kesslerAs('shop-supplier-kessler', number: '2');

/// The supplier record [id] of Kessler Conseil under this [number].
Supplier _kesslerAs(String id, {required String number}) {
  final business = demoFreelancerSpace();
  return Supplier(
    id: id,
    number: number,
    name: business.name,
    street: business.street,
    postalCode: business.postalCode,
    city: business.city,
    countryCode: business.countryCode,
  );
}

/// Lets [links] read the engagements of the teachers of a business as [held] lists them, and those of Bruno Kessler, whom
/// no practitioners' sheet of the Demo holds. Read as they stand now, one added on a teacher's sheet counts at once.
FakePartyLinkRepository demoPartyLinkEngagements(
  DemoFixture fixture,
  FakePartyLinkRepository links,
  List<PractitionerEngagement> Function(String host) held,
) {
  final since = DateTime(fixture.seededAt.year - 1);
  final kessler = demoPracticeKesslerSupplier().id;
  return links..engagementsOf = (host, id) => [
    if (id == _kesslerTeacherId)
      for (final supplier in [kessler, _otherSupplierId]) (supplierId: supplier, from: since, until: null),
    for (final e in held(host))
      if (e.practitionerId == id)
        if (e.supplierId case final supplier?) (supplierId: supplier, from: e.validFrom ?? since, until: e.validUntil),
  ];
}

/// A class Bruno Kessler held on [day], called [service], under the engagement through [supplierId].
FakeHeldClass _heldOn(DateTime day, String supplierId, String service) => (
  supplierId: supplierId,
  held: (
    day: day,
    startsAt: DateTime(day.year, day.month, day.day, _workshopHour),
    endsAt: DateTime(day.year, day.month, day.day, _workshopHour + _workshopHours),
    minutes: _workshopHours * 60,
    service: service,
  ),
);

FakePartyLinkRepository _seed(DemoFixture fixture, FakeSupplierRepository suppliers) {
  String notice(String linkId) => 'demo-party-link-notice-$linkId';
  String? nameOf(String id) =>
      [for (final p in demoSessionPractitioners.values.expand((all) => all)) if (p.id == id) p.displayName]
          .firstOrNull ??
      [for (final s in suppliers.suppliers) if (s.id == id) s.name].firstOrNull;
  final asked = fixture.seededAt.subtract(const Duration(days: demoPairAskedDaysAgo));
  final today = fixture.seededAt;
  final lindnerAsked = today.subtract(const Duration(days: demoLindnerAskedDaysAgo));
  final kessler = demoPracticeKesslerSupplier();
  final shopKessler = demoShopKesslerSupplier();
  final links = FakePartyLinkRepository(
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
    ..subjectNames[kessler.id] = kessler.name
    ..subjectNames[shopKessler.id] = shopKessler.name
    ..classesOf = ((id) => [
      if (id == _kesslerTeacherId)
        for (var d = DateTime(today.year, today.month - 1); d.isBefore(today); d = DateTime(d.year, d.month, d.day + 1))
          if (d.weekday == DateTime.tuesday)
            _heldOn(d, kessler.id, _workshop)
          else if (d.weekday == DateTime.thursday)
            _heldOn(d, _otherSupplierId, _course),
    ])
    ..seedConfirmed(
      host: demoPracticeSpaceId,
      kind: 'teacher',
      subjectId: _kesslerTeacherId,
      targetWorkspaceId: demoFreelancerSpaceId,
      on: (asked: asked, decided: asked.add(const Duration(days: demoPairAnsweredAfterDays))),
      hoursSharedFrom: DateTime(today.year, today.month - 1),
    )
    // the other direction of the link by which Kessler Conseil holds the practice as its customer, made with it
    ..seedConfirmed(
      host: demoPracticeSpaceId,
      kind: 'supplier',
      subjectId: kessler.id,
      targetWorkspaceId: demoFreelancerSpaceId,
      on: (asked: lindnerAsked, decided: lindnerAsked.add(const Duration(days: demoLindnerAnsweredAfterDays))),
    )
    ..seedConfirmed(
      host: demoShopSpaceId,
      kind: 'supplier',
      subjectId: shopKessler.id,
      targetWorkspaceId: demoFreelancerSpaceId,
      on: (asked: lindnerAsked, decided: lindnerAsked.add(const Duration(days: demoLindnerAnsweredAfterDays))),
    )
    ..seedConfirmed(
      host: 'ws-1',
      kind: 'supplier',
      subjectId: demoMemberSupplierId,
      targetWorkspaceId: demoFreelancerSpaceId,
      on: (asked: asked, decided: asked.add(const Duration(days: demoPairAnsweredAfterDays))),
    );
  return demoPartyLinkEngagements(fixture, links, (host) => demoPractitionerEngagements[host] ?? const []);
}
