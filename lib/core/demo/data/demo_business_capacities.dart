// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which businesses know the Demo's visitor, read from what the Demo already holds: the memberships of the persona, the
// engagements of the practitioner that member is, and the billing accesses it accepted. No business is built for it: a
// membership stands in the list of spaces, an engagement and an access in their own seeds.
import '../../../features/me/domain/business_capacities.dart';
import '../../../features/sessions/domain/practitioner_engagements.dart';
import '../../../features/sessions/domain/session_resources.dart';
import '../../../features/workspace/domain/member.dart';
import '../../text/collation.dart';
import '../demo_fixture.dart';
import '../demo_spaces.dart';
import '../seed/demo_session_seed.dart' show demoPractitionerEngagements, demoSessionPractitioners;

/// The businesses that know the persona of [fixture] now, by name, each with its capacities as the server orders them.
List<KnowingBusiness> demoKnowingBusinesses(DemoFixture fixture) {
  final now = fixture.seededAt;
  final today = DateTime(now.year, now.month, now.day);
  final me = fixture.profiles.myUserId;
  final home = fixture.workspaces;
  final held = <String, List<BusinessCapacity>>{};
  void add(String business, BusinessCapacity capacity) =>
      held.putIfAbsent(business, () => []).add(capacity);

  for (final m in [home.myMember, ...home.extraMyMemberships]) {
    if (m.userId != me || m.isKiosk) continue;
    add(m.workspaceId, _membership(m, today));
    for (final p in demoSessionPractitioners[m.workspaceId] ?? const <SessionPractitioner>[]) {
      if (p.memberId != m.id) continue;
      final engagements = [
        for (final e in demoPractitionerEngagements[m.workspaceId] ?? const <PractitionerEngagement>[])
          if (e.practitionerId == p.id) e,
      ];
      if (engagements.isEmpty) {
        add(m.workspaceId, _dated(BusinessCapacityKind.practitioner, null, null, today));
      }
      for (final e in engagements) {
        add(m.workspaceId, _dated(BusinessCapacityKind.practitioner, e.validFrom, e.validUntil, today));
      }
    }
  }
  for (final (:workspaceId, :grant) in fixture.stores.home.billingAccess.acceptedBy(me)) {
    add(workspaceId, _dated(BusinessCapacityKind.billing, grant.acceptedAt, grant.revokedAt, today));
  }

  final businesses = [
    for (final MapEntry(key: id, value: capacities) in held.entries)
      KnowingBusiness(
        workspaceId: id,
        name: home.workspaces.where((w) => w.id == id).firstOrNull?.name ?? DemoSpaceKey.of(id).label,
        testSide: home.testSideIds.contains(id),
        capacities: capacities,
      ),
  ];
  return businesses..sort((a, b) => compareNames(a.name ?? '', b.name ?? ''));
}

/// The membership [m]: a request while it waits, ended once the member left.
BusinessCapacity _membership(Member m, DateTime today) {
  final joined = m.joinedAt;
  return BusinessCapacity(
    m.status == MemberStatus.pending ? BusinessCapacityKind.request : BusinessCapacityKind.member,
    m.status == MemberStatus.exited ? BusinessCapacityState.ended : BusinessCapacityState.holds,
    since: joined == null ? null : DateTime(joined.year, joined.month, joined.day),
  );
}

/// A capacity from [since] to [until], where it stands [today].
BusinessCapacity _dated(BusinessCapacityKind kind, DateTime? since, DateTime? until, DateTime today) {
  DateTime? day(DateTime? at) => at == null ? null : DateTime(at.year, at.month, at.day);
  final first = day(since);
  final last = day(until);
  return BusinessCapacity(
    kind,
    last != null && !last.isAfter(today)
        ? BusinessCapacityState.ended
        : first != null && first.isAfter(today)
        ? BusinessCapacityState.ahead
        : BusinessCapacityState.holds,
    since: first,
    until: last,
  );
}
