// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's WhatsApp groups, in the reference business: one for everybody, which is the link its settings show, one for the team and one
// for the people of a class. One conversation goes on in the first of them, and one person is to be taken out of the last. The codes are
// invented and nothing opens outside.
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/demo/demo_persona.dart';
import '../../features/members/data/in_memory_whatsapp_groups.dart';
import '../../features/members/domain/whatsapp_group.dart';
import '../../features/members/providers/whatsapp_group_providers.dart';
import '../../features/workspace/domain/member.dart';
import '../../features/workspace/domain/workspace.dart' show WhatsappGroupRules;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The three groups the Demo starts with.
@visibleForTesting
const demoWhatsappGroups = [
  ManagedWhatsappGroup(id: 'whatsapp-everybody', name: 'Community', purpose: 'News for everybody', link: '${WhatsappGroupRules.linkPrefix}DemoGroupInvite1', olderApps: true),
  ManagedWhatsappGroup(
    id: 'whatsapp-team',
    name: 'Team',
    purpose: 'Who opens and who closes',
    link: '${WhatsappGroupRules.linkPrefix}DemoTeamInvite1',
    audience: WhatsappAudience(WhatsappAudienceKind.roles, roles: ['owner', 'co_owner', 'admin']),
  ),
  ManagedWhatsappGroup(
    id: 'whatsapp-yoga',
    name: 'Yoga',
    purpose: 'Changes of the hour and what to bring',
    link: '${WhatsappGroupRules.linkPrefix}DemoYogaInvite1',
    audience: WhatsappAudience(WhatsappAudienceKind.classOf, id: 'demo-service-yoga-flow'),
  ),
];

/// The conversation of the team goes on in the group for everybody.
const _tied = {'demo-conv-studio': 'whatsapp-everybody'};

/// Bruno said that he is in the group of the team and does not belong to the team any more.
final _leavers = [WhatsappLeaver(id: 'whatsapp-leaver-team', memberId: DemoPersona.member.memberId, group: 'Team')];

/// In place of whatsappGroupsFromApp: three groups in memory, for as long as the Demo is open.
final Override whatsappGroupsFromDemo = whatsappGroupRepositoryProvider.overrideWith((ref) {
  ref
    ..keepAlive()
    // listened to, not watched: another person changes who is given what and leaves the groups as they are
    ..listen(myPermissionsProvider, (_, _) {});
  Member? me() => ref.read(myMemberProvider).value;
  return InMemoryWhatsappGroups(
    demoWhatsappGroups,
    // what somebody may do follows from their membership and the open business
    ready: () => (ref.read(myMemberProvider.future), ref.read(currentWorkspaceProvider.future)).wait,
    // as on the server, nobody is given a group while the function is off
    me: () => me()?.status == MemberStatus.active && ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.whatsappIntegration) ? me()?.id : null,
    isMeant: (audience) => switch (audience.kind) {
      WhatsappAudienceKind.everybody => true,
      WhatsappAudienceKind.roles => (me()?.actsAsOwner ?? false) || (me()?.isAdmin ?? false),
      // the member of the cast takes part in the class and the administrator teaches it; nobody of it belongs to anything else a
      // group can be for
      WhatsappAudienceKind.classOf => const [DemoPersona.member, DemoPersona.admin].any((persona) => persona.memberId == me()?.id),
      WhatsappAudienceKind.activity || WhatsappAudienceKind.course || WhatsappAudienceKind.site || WhatsappAudienceKind.unknown => false,
    },
    tied: _tied,
    leavers: _leavers,
    words: (conversationId, messageIds) async => {
      for (final note in await ref.read(workspaceRepositoryProvider).fetchConversationMessages(conversationId))
        if (messageIds.contains(note.id)) note.id: note.body,
    },
    manages: () => ref.read(myPermissionsProvider).contains(WorkspacePermission.workspaceSettings),
    onOlderLink: (workspaceId, link) => ref.read(workspaceRepositoryProvider).setWhatsappGroup(workspaceId, link),
  );
});
