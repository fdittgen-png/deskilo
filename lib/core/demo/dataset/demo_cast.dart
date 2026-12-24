// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1374 / #4718 -- the cast: five people with a reason to exist on screen and the space's wall tablet, seeded into a
// space with their profiles, and a persona's view of the cast a session already has. One library, because the
// memberships it seeds from are visible to tests only.
import 'package:meta/meta.dart';

import '../data/fixture_clock.dart';
import '../data/profile_repository.dart';
import '../data/workspace_repository.dart';
import '../seed/demo_class_bookings.dart' show demoClassRegulars;
import '../seed/demo_rights_seed.dart';
import '../seed/demo_session_facts.dart' show demoRosterMemberNames;
import 'demo_dataset_domain.dart';

/// The cast. Ids are stable so a story can be told about them in tests
/// and in the guides.
class DemoPerson {
  const DemoPerson({
    required this.memberId,
    required this.userId,
    required this.name,
    required this.subscriptionPct,
    this.status = MemberStatus.active,
    this.isAdmin = false,
    this.isOwner = false,
    this.isKiosk = false,
    this.email = '',
    this.phone = '',
    this.address = '',
  });

  final String memberId;
  final String userId;
  final String name;
  final int subscriptionPct;
  final MemberStatus status;
  final bool isAdmin;
  final bool isOwner;

  /// #2327 — a wall tablet's account rather than a person (0043).
  final bool isKiosk;

  /// #1514 — the contact block a guide screenshot exists to document.
  ///
  /// Invented, and obviously so: `@example.test` is reserved by RFC 2606
  /// and can never reach anybody, and the numbers are France's fictional
  /// `+3363998xxxx` range. A demonstration that shows blank fields where
  /// the product shows an address is not a demonstration of the product,
  /// and it is what sends somebody back to shooting a real workspace.
  final String email;
  final String phone;
  final String address;
}

/// Five people, each with a reason to exist on screen.
const demoCast = <DemoPerson>[
  // The visitor: an owner, so every administrative surface has something
  // to show. Her own booking is today's.
  DemoPerson(
    memberId: 'member-1',
    userId: 'user-1',
    name: 'Ada Lindqvist',
    subscriptionPct: 100,
    isAdmin: true,
    isOwner: true,
    email: 'ada.lindqvist@example.test',
    phone: '+33639980101',
    address: '12 rue des Lilas\n34120 Pézenas',
  ),
  // A half-time member with an unpaid bill: the money screens need
  // somebody who owes something, and the dunning rules need a target.
  DemoPerson(
    memberId: 'member-2',
    userId: 'user-2',
    name: 'Bruno Kessler',
    subscriptionPct: 50,
    email: 'bruno.kessler@example.test',
    phone: '+33639980102',
    address: '5 place du Marché\n34120 Pézenas',
  ),
  // Checked in right now, so the plan shows an occupied seat — and an
  // administrator, which is the Admin persona of #1376: somebody who
  // runs the day without owning the space.
  DemoPerson(
    memberId: 'member-3',
    userId: 'user-3',
    name: 'Chiara Rossi',
    subscriptionPct: 100,
    isAdmin: true,
    email: 'chiara.rossi@example.test',
    phone: '+33639980103',
    address: '8 chemin de la Source\n34120 Pézenas',
  ),
  // Waiting to be admitted: the decision surfaces need a decision.
  DemoPerson(
    memberId: 'member-4',
    userId: 'user-4',
    name: 'Dov Meir',
    subscriptionPct: 50,
    status: MemberStatus.pending,
    email: 'dov.meir@example.test',
    phone: '+33639980104',
  ),
  // Paused: a status that is neither active nor gone, which the members
  // screen must render honestly.
  DemoPerson(
    memberId: 'member-5',
    userId: 'user-5',
    name: 'Elise Fontaine',
    subscriptionPct: 100,
    status: MemberStatus.paused,
    email: 'elise.fontaine@example.test',
    phone: '+33639980105',
    address: '3 avenue de la Gare\n34120 Pézenas',
  ),
];

/// #2327 — the space's wall tablet: an account, not a person, so it is
/// not in [demoCast]. It has a membership flagged as a kiosk, which is
/// what the router locks to the kiosk screen, and the persona ring can
/// look through it.
const demoKioskDevice = DemoPerson(
  memberId: 'member-kiosk',
  userId: 'user-kiosk',
  name: 'Front desk tablet',
  subscriptionPct: 0,
  isKiosk: true,
);

/// Every membership the space has: the cast and its tablet.
@visibleForTesting
const demoMemberships = [...demoCast, demoKioskDevice];

/// Seeds [workspaces] with the cast.
void seedDemoPeople(FakeWorkspaceRepository workspaces) =>
    _seedDemoPeopleAs(workspaces, demoCast.first);

/// Moves the "mine" pointer to [me] over the cast the session ALREADY
/// has (#1565).
///
/// [_seedDemoPeopleAs] rebuilds the membership rows from [demoCast], which
/// is right at session creation and on Reset and wrong everywhere else:
/// a persona switch went through it, so an owner who had just changed
/// Bruno's subscription percentage, paused somebody, or added a managed
/// member watched all of it disappear the moment they looked at the
/// space through another pair of eyes. A viewpoint change must not be a
/// reseed.
///
/// The membership row for [me] normally exists already — the personas
/// are people in the dataset — so this only swaps which row is
/// `myMember`. It is synthesised from the canonical person only when the
/// session no longer has one, which keeps the switch from failing closed
/// on a cast a visitor edited.
void viewDemoPeopleAs(FakeWorkspaceRepository workspaces, DemoPerson me) {
  final everybody = [workspaces.myMember, ...workspaces.otherMembers];
  final mine =
      everybody.where((m) => m.id == me.memberId).firstOrNull ?? _memberOf(me);
  workspaces.myMember = mine;
  workspaces.otherMembers
    ..clear()
    ..addAll(everybody.where((m) => m.id != mine.id));
  // The names and e-mails are NOT rebuilt: they are session data too, and
  // a member added during the session has a row in them.
}

Member _memberOf(DemoPerson person) => Member(
  id: person.memberId,
  workspaceId: 'ws-1',
  userId: person.userId,
  isAdmin: person.isAdmin,
  isOwner: person.isOwner,
  isKiosk: person.isKiosk,
  status: person.status,
  subscriptionPct: person.subscriptionPct,
);

/// Seeds the cast with [me] as the signed-in member (#1376).
///
/// The visitor is one of the cast rather than a sixth invisible person,
/// so a persona has real bookings, real bills and a place on the plan.
/// Everybody else is in `otherMembers`, which is what the directory,
/// the plan and the money screens read.
///
/// CANONICAL seeding, so session creation and Reset only (#1565): it
/// clears and rebuilds the membership rows, which discards whatever the
/// session did to them. A persona switch calls [viewDemoPeopleAs].
void _seedDemoPeopleAs(FakeWorkspaceRepository workspaces, DemoPerson me) {
  workspaces.myMember = _memberOf(me);
  workspaces.otherMembers
    ..clear()
    ..addAll([
      for (final person in demoMemberships)
        if (person.memberId != me.memberId) _memberOf(person),
    ]);

  // #1514 — the names and e-mails the screens actually read. `Member`
  // carries neither: a directory row is named through `fetchMemberNames`
  // and the contact block through `fetchMemberEmails`. Without these the
  // cast exists in the fixture and nowhere a person can see, which is
  // what made a demonstration screenshot look emptier than the product
  // and sent the last batch back to a real workspace.
  workspaces.memberNames
    ..clear()
    ..addEntries([
      for (final person in demoMemberships)
        MapEntry(person.memberId, person.name),
      // the studio's roster people are named too: the door tablet greets the one it checks in by this name
      ...demoRosterMemberNames.entries,
      ...demoClassRegulars.entries,
    ]);
  workspaces.memberEmails
    ..clear()
    ..addEntries([
      for (final person in demoCast)
        if (person.email.isNotEmpty) MapEntry(person.memberId, person.email),
    ]);
}

/// The cast's own profile rows (#1514).
///
/// `Profile` is where a display name, a telephone number and a postal
/// address live; `Member` has none of them. This is what lets the
/// profile sheet, the directory and an invoice's recipient block render
/// a whole person in Demo — the condition under which "shoot in Demo"
/// can replace redacting a real workspace band by band.
FakeProfileRepository demoProfiles({DemoPerson? me, DateTime? today}) {
  final visitor = me ?? demoCast.first;
  final rights = demoRightsRequests(today ?? kTestNow);
  return FakeProfileRepository(
    myUserId: visitor.userId,
    profiles: [
      for (final person in demoMemberships)
        Profile(
          id: person.userId,
          displayName: person.name,
          whatsapp: person.phone,
          address: person.address,
          countryCode: 'FR',
        ),
    ],
  )..rightsRequests.addAll(rights);
}
