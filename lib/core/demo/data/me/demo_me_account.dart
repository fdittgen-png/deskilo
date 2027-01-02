// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's personal account: one in-memory account of Me, whose businesses and accesses are read from what the Demo
// already holds, and which also answers for leaving a space.
import '../../dataset/demo_cast.dart' show demoCast;
import '../../dataset/demo_dataset_domain.dart'
    show EventAction, EventStatus, EventType, MemberStatus, ReservationStatus, WorkspaceEvent;
import '../../demo_fixture.dart';
import '../../demo_space_routing.dart' show kDemoInstallationId;
import '../me_repository.dart';
import 'demo_business_capacities.dart';

/// The accounts of each Demo that runs.
final _accountsOf = Expando<FakeMeRepository>('accounts of the Demo');

/// The accounts at the fictional installation of [fixture], the same ones however often they are asked for: what a visitor
/// chose about who sees them holds after they signed out, until the Demo is started anew.
FakeMeRepository demoMe(DemoFixture fixture) => _accountsOf[fixture] ??= _openAccounts(fixture);

/// The persona's personal home at the fictional installation: its chosen spaces are named by network reference. Everybody of
/// the Demo has an account there, under the name their profile bears.
FakeMeRepository _openAccounts(DemoFixture fixture) {
  // Whoever is looked through leaves for themself: the next person is still a member.
  final left = <(String person, String business)>{};
  Set<String> leftByMe() => {
    for (final (person, business) in left)
      if (person == fixture.profiles.myUserId) business,
  };
  return FakeMeRepository(
      homeInstallationId: kDemoInstallationId,
      currentUser: () => fixture.profiles.myUserId,
      accounts: {
        for (final person in fixture.profiles.profiles)
          person.id: FakeAccount(
            name: person.displayName,
            // the owner has written what she does, so that the page shows who may see it
            profession: person.id == demoCast.first.userId ? 'Designer' : '',
            spaces: _spacesOf(fixture, person.id),
          ),
      },
    )
    ..onLeave = ((business) {
      if (left.add((fixture.profiles.myUserId, business))) _tellWhoLeft(fixture, business);
    })
    ..relations = (() => demoWorkspaceRefs(fixture, left: leftByMe()))
    ..knowingBusinesses = (() => demoKnowingBusinesses(fixture, left: leftByMe()))
    ..billingSources = (() => demoBillingSources(fixture));
}

/// The notice that whoever is looked through left the Demo's first business, once, as leave_workspace writes it: with the number
/// of bookings still ahead. Who only waited for an answer leaves none.
void _tellWhoLeft(DemoFixture fixture, String business) {
  final me = fixture.workspaces.myMember, now = fixture.reservations.now();
  if (business != fixture.events.workspaceId || me.workspaceId != business) return;
  if (me.status != MemberStatus.active && me.status != MemberStatus.paused) return;
  fixture.events.events.add(WorkspaceEvent(
    id: 'left-${fixture.events.events.length + 1}',
    workspaceId: business,
    type: EventType.memberLeft,
    action: EventAction.created,
    actorMemberId: me.id,
    subjectMemberId: me.id,
    payload: {
      'bookings': fixture.reservations.reservations
          .where((r) => r.memberId == me.id && r.status == ReservationStatus.reserved && r.startsAt.isAfter(now))
          .length,
    },
    status: EventStatus.applied,
    createdAt: now,
  ));
}

/// The businesses the account [userId] is an active member of.
Set<String> _spacesOf(DemoFixture fixture, String userId) => {
  for (final space in [fixture.workspaces, for (final listing in fixture.listings) listing.workspaces])
    for (final m in [space.myMember, ...space.otherMembers])
      if (m.userId == userId && m.status == MemberStatus.active) m.workspaceId,
};

/// Leaving a space goes to the persona's own account [me], so the list of businesses follows it.
FakeMeRepository demoAccessOf(Object me) => me is FakeMeRepository ? me : FakeMeRepository();
