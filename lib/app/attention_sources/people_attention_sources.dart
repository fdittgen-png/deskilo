// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people's work on What needs you: the data-subject requests the
// business has to answer, and the links other businesses asked of it. Each
// source reads the provider its own screen reads and counts what that screen
// shows as waiting. Built here, where the features are composed, so neither
// the profile, the money nor the workspace imports another for it
// (attention_wiring.dart registers them).

import '../../features/members/application/whatsapp_group_commands.dart';
import '../../features/members/providers/whatsapp_group_providers.dart';
import '../../features/money/domain/billing_party_link.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/profile/application/privacy_admin.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/waiting_figures.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/figured_attention_source.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The people's sources, in the order lib/app registers them.
final peopleAttentionSources = [
  _rightsRequestsAttention,
  _linkRequestsAttention,
  _whatsappLeaversAttention,
];

/// The data-subject requests still waiting for an answer (received or
/// extended), as the "Open" chip of the personal data page keeps them, for
/// whoever answers them. The line is as old as the oldest request and due on
/// the earliest day an answer is owed, extensions counted.
///
/// The page's address lies under the members' pages, whose door asks for
/// managing the members, so the line asks for that as well as the privacy
/// right: it never leads someone to a page that sends them back.
final _rightsRequestsAttention = figuredAttentionSource(
  id: 'rightsRequests',
  features: const [WorkspaceFeature.memberDataExport],
  permissions: const {
    WorkspacePermission.managePrivacy,
    WorkspacePermission.manageMembers,
  },
  reads: [workspaceRightsRequestsProvider],
  single: (ref, workspaceId) async {
    final open = [
      for (final r in await ref.watch(workspaceRightsRequestsProvider(workspaceId).future))
        if (r.status == 'received' || r.status == 'extended') r,
    ];
    return WaitingFigure(
      count: open.length,
      since: oldestOf([for (final r in open) r.receivedAt]),
      due: oldestOf([for (final r in open) r.answerBy]),
    );
  },
  lines: (_) => (figure) => [
    if (figure.count > 0)
      Attention(
        kind: AttentionKind.person,
        subject: 'rightsRequests',
        action: AttentionAction.answerRightsRequests,
        count: figure.count,
        route: '/members/privacy',
        waitingSince: figure.since,
        dueOn: figure.due,
      ),
  ],
);

/// The links other businesses asked of this one and nobody has confirmed or
/// refused: a customer's, and a teacher's or a supplier's, the two lists of
/// the business links page, counted together because one page answers both.
/// For whoever may answer them, which is who may open that page.
final _linkRequestsAttention = figuredAttentionSource(
  id: 'linkRequests',
  permissions: const {WorkspacePermission.manageMembers},
  reads: [askedBillingPartyLinksProvider, askedPartyLinksProvider],
  single: (ref, workspaceId) async {
    // Both lists are read at once; either failing is this part not read.
    final (customers, parties) = await (
      ref.watch(askedBillingPartyLinksProvider(workspaceId).future),
      ref.watch(askedPartyLinksProvider(workspaceId).future),
    ).wait;
    final asked = [
      for (final l in customers)
        if (l.state == BillingPartyLinkState.requested) l.requestedAt,
      for (final l in parties)
        if (l.state == BillingPartyLinkState.requested) l.requestedAt,
    ];
    return WaitingFigure(count: asked.length, since: oldestOf(asked));
  },
  lines: (_) => (figure) => [
    if (figure.count > 0)
      Attention(
        kind: AttentionKind.person,
        subject: 'linkRequests',
        action: AttentionAction.answerLinkRequests,
        count: figure.count,
        route: '/settings/customer-links',
        waitingSince: figure.since,
      ),
  ],
);

/// Who said "I am in" of a WhatsApp group that is no longer meant for them: one line for each, for whoever manages the groups. It has
/// no figure, because every line names its person and ends by itself.
final _whatsappLeaversAttention = AttentionSource(
  id: 'whatsappLeavers',
  feature: WorkspaceFeature.whatsappIntegration,
  // the server also answers whoever has the integrations only, but the page of the groups opens with the settings
  permissions: const {WorkspacePermission.workspaceSettings},
  reads: [whatsappLeaversProvider],
  lines: (ref) async {
    final commands = ref.watch(whatsappGroupCommandsProvider);
    final workspaceId = await currentWorkspaceId(ref);
    if (workspaceId == null || !ref.mounted) return const [];
    return [
      for (final leaver in await ref.watch(whatsappLeaversProvider(workspaceId).future))
        Attention(
          kind: AttentionKind.person,
          subject: 'whatsappLeavers',
          action: AttentionAction.takeOutOfGroup,
          record: leaver.id,
          route: '/workspace-settings',
          leaver: (memberId: leaver.memberId, group: leaver.group, place: leaver.place),
          done: () async {
            await commands.takenOut(workspaceId, leaver.id);
            ref.invalidate(whatsappLeaversProvider(workspaceId));
          },
        ),
    ];
  },
);
