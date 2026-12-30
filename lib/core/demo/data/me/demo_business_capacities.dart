// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which businesses the Demo's visitor is related to and which know them, read from what the Demo already holds: the
// memberships of the persona, the engagements of the practitioner that member is, and the billing accesses it accepted. No
// business is built for it: a membership stands in the list of spaces, an engagement and an access in their own seeds.
import '../../../text/collation.dart';
import '../../dataset/demo_dataset_domain.dart' show Member, MemberStatus;
import '../../demo_fixture.dart';
import '../../demo_space_routing.dart' show kDemoInstallationId;
import '../../demo_spaces.dart';
import '../../seed/demo_session_seed.dart' show demoEngagementDays;
import 'demo_me_domain.dart';

/// The businesses that know the persona of [fixture] now, by name, each with its capacities as the server orders them.
///
/// A business of [left] was left during the visit: its membership is over today, the other capacities stay.
List<KnowingBusiness> demoKnowingBusinesses(DemoFixture fixture, {Set<String> left = const {}}) {
  final now = fixture.seededAt;
  final today = DateTime(now.year, now.month, now.day);
  final me = fixture.profiles.myUserId;
  final home = fixture.workspaces;
  final held = <String, List<BusinessCapacity>>{};
  void add(String business, BusinessCapacity capacity) =>
      held.putIfAbsent(business, () => []).add(capacity);

  for (final m in [home.myMember, ...home.extraMyMemberships]) {
    if (m.userId != me || m.isKiosk) continue;
    add(m.workspaceId, _membership(m, today, left: left.contains(m.workspaceId)));
    for (final (:since, :until) in demoEngagementDays(m.workspaceId, m.id)) {
      add(m.workspaceId, _dated(BusinessCapacityKind.practitioner, since, until, today));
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

/// The businesses the persona of [fixture] belongs to now or has asked to join, as their personal home names them. A business
/// of [left] was left during the visit.
List<PersonalWorkspaceRef> demoWorkspaceRefs(DemoFixture fixture, {Set<String> left = const {}}) {
  final me = fixture.profiles.myUserId, home = fixture.workspaces;
  final mine = {
    for (final m in [home.myMember, ...home.extraMyMemberships])
      if (m.userId == me && !m.isKiosk) m.workspaceId: m,
  };
  return [
    // the one list holds the row of every business the persona is related to
    for (final w in home.workspaces.toList()..sort((a, b) => a.id.compareTo(b.id)))
      PersonalWorkspaceRef(
        networkId: '$kDemoInstallationId:${w.id}',
        hostedHere: true,
        freshness: RefFreshness.local,
        status: left.contains(w.id)
            ? RefStatus.exited
            : switch (mine[w.id]?.status) {
                MemberStatus.paused => RefStatus.paused,
                MemberStatus.pending => RefStatus.pending,
                // who is only billed there belongs to it no more than somebody who left
                MemberStatus.exited || MemberStatus.customer => RefStatus.exited,
                MemberStatus.active || null => RefStatus.active,
              },
        label: w.name,
      ),
  ];
}

/// The accesses to invoices the persona accepted and still holds, by business and then by the day they were accepted.
List<BillingAccessSource> demoBillingSources(DemoFixture fixture) {
  final held = [
    for (final row in fixture.stores.home.billingAccess.acceptedBy(fixture.profiles.myUserId))
      if (row.grant.revokedAt == null) row,
  ];
  return [
    for (final (:workspaceId, :grant) in held) BillingAccessSource(grantId: grant.id, workspaceId: workspaceId),
  ];
}

/// The membership [m]: a request while it waits, ended once the member left, today where they [left] in this visit.
BusinessCapacity _membership(Member m, DateTime today, {required bool left}) {
  final joined = m.joinedAt;
  return BusinessCapacity(
    m.status == MemberStatus.pending ? BusinessCapacityKind.request : BusinessCapacityKind.member,
    left || m.status == MemberStatus.exited ? BusinessCapacityState.ended : BusinessCapacityState.holds,
    since: joined == null ? null : DateTime(joined.year, joined.month, joined.day),
    until: left ? today : null,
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
