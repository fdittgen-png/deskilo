// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people's work on What needs you: the data-subject requests the
// business has to answer, and the links other businesses asked of it. Each
// source reads the provider its own screen reads and counts what that screen
// shows as waiting. Built here, where the features are composed, so neither
// the profile, the money nor the workspace imports another for it
// (attention_wiring.dart registers them).
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../../features/money/domain/billing_party_link.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/profile/application/privacy_admin.dart';
import '../../features/workspace/domain/attention.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/attention_sources.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The people's sources, in the order lib/app registers them.
final peopleAttentionSources = [
  _rightsRequestsAttention,
  _linkRequestsAttention,
];

/// The open business's id, or null while there is none.
Future<String?> _workspaceId(Ref ref) async =>
    (await ref.watch(currentWorkspaceProvider.future))?.id;

/// The data-subject requests still waiting for an answer (received or
/// extended), as the "Open" chip of the personal data page keeps them, for
/// whoever answers them. The line is as old as the oldest request and due on
/// the earliest day an answer is owed, extensions counted.
///
/// The page's address lies under the members' pages, whose door asks for
/// managing the members, so the line asks for that as well as the privacy
/// right: it never leads someone to a page that sends them back.
final _rightsRequestsAttention = AttentionSource(
  id: 'rightsRequests',
  feature: WorkspaceFeature.memberDataExport,
  permissions: const {
    WorkspacePermission.managePrivacy,
    WorkspacePermission.manageMembers,
  },
  reads: [workspaceRightsRequestsProvider],
  lines: (ref) async {
    final id = await _workspaceId(ref);
    if (id == null) return const [];
    final open = [
      for (final r in await ref.watch(
        workspaceRightsRequestsProvider(id).future,
      ))
        if (r.status == 'received' || r.status == 'extended') r,
    ];
    if (open.isEmpty) return const [];
    return [
      Attention(
        kind: AttentionKind.person,
        subject: 'rightsRequests',
        action: AttentionAction.answerRightsRequests,
        count: open.length,
        route: '/members/privacy',
        waitingSince: oldestOf([for (final r in open) r.receivedAt]),
        dueOn: oldestOf([for (final r in open) r.answerBy]),
      ),
    ];
  },
);

/// The links other businesses asked of this one and nobody has confirmed or
/// refused: a customer's, and a teacher's or a supplier's, the two lists of
/// the business links page, counted together because one page answers both.
/// For whoever may answer them, which is who may open that page.
final _linkRequestsAttention = AttentionSource(
  id: 'linkRequests',
  permissions: const {WorkspacePermission.manageMembers},
  reads: [askedBillingPartyLinksProvider, askedPartyLinksProvider],
  lines: (ref) async {
    final id = await _workspaceId(ref);
    if (id == null) return const [];
    // Both lists are read at once; either failing is this part not read.
    final (customers, parties) = await (
      ref.watch(askedBillingPartyLinksProvider(id).future),
      ref.watch(askedPartyLinksProvider(id).future),
    ).wait;
    final asked = [
      for (final l in customers)
        if (l.state == BillingPartyLinkState.requested) l.requestedAt,
      for (final l in parties)
        if (l.state == BillingPartyLinkState.requested) l.requestedAt,
    ];
    if (asked.isEmpty) return const [];
    return [
      Attention(
        kind: AttentionKind.person,
        subject: 'linkRequests',
        action: AttentionAction.answerLinkRequests,
        count: asked.length,
        route: '/settings/customer-links',
        waitingSince: oldestOf(asked),
      ),
    ];
  },
);
