// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- the Demo's links of teachers and suppliers to the businesses they are (1109): Bruno Kessler, who
// sells the Atelier its mats, runs Kessler Conseil on DesKilo; the Atelier's supplier record is linked to it, confirmed.
// A link asked of a business tells its owner in the inbox, as the server does. The codes are the businesses' link
// codes, shared with the billing customers' links.
import '../../../features/events/domain/workspace_event.dart';
import '../../../features/money/domain/billing_party_link.dart';
import '../../../features/money/domain/party_link.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/workspace_permission.dart';
import '../data/fake_party_links.dart';
import '../data/supplier_repository.dart';
import '../demo_dataset.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import 'demo_freelancer_seed.dart' show demoBillingPartyLinks, demoFreelancerSpace;
import 'demo_practice_seed.dart' show demoPracticeSpace;
import 'demo_session_seed.dart' show demoSessionPractitioners;

/// The Demo's party links: one set, whichever space is open.
FakePartyLinkRepository demoPartyLinks(DemoFixture fixture, FakeSupplierRepository suppliers) =>
    _sessions[fixture] ??= _seed(fixture, suppliers);

final _sessions = Expando<FakePartyLinkRepository>('party links');

/// How many days before the Demo's day the Atelier asked Kessler Conseil, and how many days later it confirmed.
const _askedDaysAgo = 40, _answeredAfterDays = 1;

FakePartyLinkRepository _seed(DemoFixture fixture, FakeSupplierRepository suppliers) {
  Future<Member?> mine(String workspaceId) async => (await fixture.workspaces.fetchMyMembers())
      .where((m) => m.workspaceId == workspaceId && m.status == MemberStatus.active)
      .firstOrNull;
  String notice(String linkId) => 'demo-party-link-notice-$linkId';
  final codes = demoBillingPartyLinks(fixture);
  final repository = FakePartyLinkRepository(
    businesses: {
      for (final w in fixture.workspaces.workspaces) w.id: w.name,
      for (final w in [demoFreelancerSpace(), demoPracticeSpace()]) w.id: w.name,
    },
    useCode: codes.useCode,
    clock: () => fixture.seededAt,
    mayManage: (workspaceId, kind) async => effectivePermissions(
      await mine(workspaceId),
      fixture.workspaces.workspaces.where((w) => w.id == workspaceId).firstOrNull,
    ).contains(switch (kind) {
      PartyLinkKind.teacher => WorkspacePermission.manageServices,
      PartyLinkKind.supplier => WorkspacePermission.managePurchases,
    }),
    isAdminOf: (workspaceId) async {
      final m = await mine(workspaceId);
      return m != null && (m.isAdmin || m.isOwner);
    },
    onRequested: (targetWorkspaceId, linkId) {
      // the business asked's owner is the actor and the subject, as 1109 tells it; the Demo's only business that can
      // be asked with a member to tell is the practice
      if (targetWorkspaceId != demoPracticeSpaceId) return;
      final owner = demoCast.first.memberId;
      fixture.events.events.add(
        WorkspaceEvent(
          id: notice(linkId),
          workspaceId: targetWorkspaceId,
          type: EventType.partyLinkRequested,
          action: EventAction.created,
          actorMemberId: owner,
          subjectMemberId: owner,
          payload: {'link': linkId},
          status: EventStatus.applied,
          createdAt: fixture.seededAt,
        ),
      );
    },
    onEnded: (linkId) {
      final events = fixture.events.events;
      for (var i = 0; i < events.length; i++) {
        if (events[i].id != notice(linkId)) continue;
        events[i] = events[i].copyWith(payload: {...events[i].payload, 'ended': true});
      }
    },
  );
  final asked = fixture.seededAt.subtract(const Duration(days: _askedDaysAgo));
  return repository
    ..nameOf = ((id) =>
        [for (final p in demoSessionPractitioners.values.expand((all) => all)) if (p.id == id) p.displayName].firstOrNull ??
        [for (final s in suppliers.suppliers) if (s.id == id) s.name].firstOrNull)
    ..seed(
    'ws-1',
    PartyLink(
      id: 'demo-party-link-mats',
      kind: PartyLinkKind.supplier,
      subjectId: 'demo-supplier-mats',
      targetWorkspaceId: demoFreelancerSpaceId,
      state: BillingPartyLinkState.confirmed,
      requestedAt: asked,
      decidedAt: asked.add(const Duration(days: _answeredAfterDays)),
      business: demoFreelancerSpace().name,
    ),
  );
}
