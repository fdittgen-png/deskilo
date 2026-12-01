// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the Demo's links of billing customers to the businesses they are.
// Kessler Conseil's customer Lindner Beratung is the Berlin practice (`ws-7`):
// Bruno asked with the practice's business id and Ada, its owner, confirmed.
// The link grants nothing: Ada reads Lindner Beratung's invoices through the
// billing-access grant she accepted, never through the link.
//
// The rights are the persona's own, as live mode reads them: asking needs
// `manageBillingCustomers` in the seller, answering needs an admin of the
// business asked. A new request tells the business asked once, in its inbox.
import '../../../features/events/domain/workspace_event.dart';
import '../../../features/money/domain/billing_party_link.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/workspace_permission.dart';
import '../data/fake_billing_party_links.dart';
import '../demo_dataset.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import '../demo_spaces.dart';
import 'demo_freelancer_seed.dart' show demoFreelancerSpace, demoKesslerLindnerId;
import 'demo_practice_seed.dart' show demoPracticeSpace;

/// The Demo's verified link: Lindner Beratung → the Berlin practice.
const demoLindnerLinkId = 'demo-link-lindner';

/// The Demo session's links: between businesses, so one set for the fixture,
/// whichever space is open and whoever the persona is.
FakeBillingPartyLinkRepository demoBillingPartyLinks(DemoFixture fixture) =>
    _sessions[fixture] ??= seedDemoBillingPartyLinks(fixture);

final _sessions = Expando<FakeBillingPartyLinkRepository>('billing party links');

FakeBillingPartyLinkRepository seedDemoBillingPartyLinks(DemoFixture fixture) {
  Future<Member?> mine(String workspaceId) async =>
      (await fixture.workspaces.fetchMyMembers())
          .where(
            (m) =>
                m.workspaceId == workspaceId && m.status == MemberStatus.active,
          )
          .firstOrNull;
  final repository = FakeBillingPartyLinkRepository(
    // every business of the Demo by name, whichever persona reads: the
    // seller's name is what the business asked reads, member there or not
    businesses: {
      for (final w in fixture.workspaces.workspaces) w.id: w.name,
      for (final w in [demoFreelancerSpace(), demoPracticeSpace()]) w.id: w.name,
    },
    clock: () => fixture.seededAt,
    mayManage: (workspaceId) async => effectivePermissions(
      await mine(workspaceId),
      fixture.workspaces.workspaces
          .where((w) => w.id == workspaceId)
          .firstOrNull,
    ).contains(WorkspacePermission.manageBillingCustomers),
    isAdminOf: (workspaceId) async {
      final m = await mine(workspaceId);
      return m != null && (m.isAdmin || m.isOwner);
    },
    onRequested: (targetWorkspaceId, linkId) {
      // the business asked's owner is the actor and the subject, as 1049
      // tells it; the Demo's only business that can be asked is the practice
      final owner = targetWorkspaceId == demoPracticeSpaceId
          ? demoCast.first.memberId
          : null;
      if (owner == null) return;
      fixture.events.events.add(
        WorkspaceEvent(
          id: 'demo-link-notice-$linkId',
          workspaceId: targetWorkspaceId,
          type: EventType.billingPartyLinkRequested,
          action: EventAction.created,
          actorMemberId: owner,
          subjectMemberId: owner,
          payload: {'link': linkId},
          status: EventStatus.applied,
          createdAt: fixture.seededAt,
        ),
      );
    },
    onEnded: (linkId, state) {
      final events = fixture.events.events;
      final i = events.indexWhere((e) => e.id == 'demo-link-notice-$linkId');
      if (i < 0) return;
      events[i] = events[i].copyWith(
        payload: {...events[i].payload, 'ended': state.name},
      );
    },
  );
  for (final key in DemoSpaceKey.values) {
    for (final p in fixture.stores.at(key).billingCustomers.of(key.id)) {
      repository.customerNames[p.subjectId] = p.displayName;
    }
  }
  final asked = fixture.seededAt.subtract(const Duration(days: 20));
  repository.seed(
    demoFreelancerSpaceId,
    repository.customerNames[demoKesslerLindnerId] ?? 'Lindner Beratung',
    BillingPartyLink(
      id: demoLindnerLinkId,
      subjectId: demoKesslerLindnerId,
      targetWorkspaceId: demoPracticeSpaceId,
      state: BillingPartyLinkState.confirmed,
      requestedAt: asked,
      decidedAt: asked.add(const Duration(days: 1)),
    ),
  );
  return repository;
}
