// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo refuses what the server refuses while a function is switched off: with the same code, the same detail, and
// after the right was asked. What takes away or ends goes on working.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/features/directory/domain/messenger_kinds.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/conversation.dart';
import 'package:deskilo/features/workspace/domain/managed_access.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _someone = PersonalInfo(firstName: 'Ada', lastName: 'Lovelace');
const _named = ManagedAccess(memberIds: {'member-2'}, narrowed: true);

const _other = Member(
  id: 'member-2', workspaceId: 'ws-1', userId: 'user-2', isAdmin: false, isOwner: false, status: MemberStatus.active);

/// A business where every function is on, or only those besides [off].
FakeWorkspaceRepository _space([Set<WorkspaceFeature> off = const {}]) => FakeWorkspaceRepository.withWorkspace(
      featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: !off.contains(f)},
    )
      ..otherMembers.add(_other)
      ..conversations.add(Conversation(id: 'open', kind: ConversationKind.group, title: 'Team', lastAt: kTestNow));

typedef _Act = Future<Object?> Function(FakeWorkspaceRepository space);

/// What the server refuses while the function is off, by function.
final Map<WorkspaceFeature, Map<String, _Act>> _refused = {
  WorkspaceFeature.managedProfiles: {'create_managed_member': (s) => s.createManagedMember('ws-1', _someone)},
  WorkspaceFeature.managedProfileAccess: {
    'create_managed_member with names': (s) => s.createManagedMember('ws-1', _someone, access: _named),
    'set_managed_access': (s) => s.setManagedAccess('member-2', _named).then((_) => null),
  },
  WorkspaceFeature.coOwner: {
    'set_co_owner active': (s) => s.setCoOwner('member-2', CoOwnerStatus.active).then((_) => null),
    'set_co_owner passive': (s) => s.setCoOwner('member-2', CoOwnerStatus.passive).then((_) => null),
  },
  WorkspaceFeature.nfcBadges: {
    'register_nfc_badge': (s) => s.registerNfcBadge('ws-1', 'member-2', uid: '01').then((_) => null),
    'register_my_nfc_badge': (s) => s.registerMyNfcBadge('ws-1', uid: '02').then((_) => null),
  },
  WorkspaceFeature.qrBadges: {
    'issue_member_badge': (s) => s.issueMemberBadge('ws-1', 'member-2'),
    'issue_my_badge': (s) => s.issueMyBadge('ws-1'),
  },
  WorkspaceFeature.kioskMode: {
    'set_member_kiosk': (s) => s.setMemberKiosk('member-2', isKiosk: true).then((_) => null),
  },
  WorkspaceFeature.roleManagement: {
    'request_matrix_change': (s) => s.setRolePermissions('ws-1', 'member', const []).then((_) => null),
    'request_matrix_permission': (s) =>
        s.setRolePermission('ws-1', 'member', 'manageMembers', enabled: true).then((_) => null),
  },
  WorkspaceFeature.memberNotifications: {
    'create_group_conversation': (s) => s.createGroupConversation('ws-1', title: 'New', memberIds: const ['member-2']),
    'direct_conversation': (s) => s.openDirectConversation('ws-1', otherMemberId: 'member-2'),
    'send_conversation_message_v2': (s) => s.sendConversationMessage('open', 'Hello').then((_) => null),
    'add_conversation_participant': (s) => s.addParticipant('open', 'member-2').then((_) => null),
    'send_member_note': (s) => s.sendMemberNote('ws-1', toMemberId: 'member-2', body: 'Hello').then((_) => null),
  },
};

/// Refused with [code] and [details].
Matcher _refuses(String code, [Object? details = anything]) => throwsA(isA<PostgrestException>()
    .having((e) => e.code, 'code', code)
    .having((e) => e.details, 'details', details));

void main() {
  for (final MapEntry(key: feature, value: acts) in _refused.entries) {
    for (final MapEntry(key: name, value: act) in acts.entries) {
      test('${feature.name}: $name is refused while it is off, and done while it is on', () async {
        await expectLater(act(_space()), completes);
        await expectLater(act(_space({feature})), _refuses(DkCode.dkg01, '{"feature":"${feature.dbKey}"}'));
      });
    }
  }

  test('who has no right hears that first, and nothing about the function', () async {
    final space = _space({
      WorkspaceFeature.managedProfiles, WorkspaceFeature.coOwner, WorkspaceFeature.qrBadges, WorkspaceFeature.nfcBadges,
      WorkspaceFeature.kioskMode, WorkspaceFeature.roleManagement, WorkspaceFeature.managedProfileAccess,
    })
      ..myMember = _other;
    for (final act in <_Act>[
      _refused[WorkspaceFeature.managedProfiles]!.values.first,
      _refused[WorkspaceFeature.managedProfileAccess]!.values.last,
      _refused[WorkspaceFeature.coOwner]!.values.first,
      _refused[WorkspaceFeature.qrBadges]!.values.first,
      _refused[WorkspaceFeature.nfcBadges]!.values.first,
      _refused[WorkspaceFeature.kioskMode]!.values.first,
      ..._refused[WorkspaceFeature.roleManagement]!.values,
    ]) {
      await expectLater(act(space), _refuses(DkCode.dkn01));
    }
    // one's own badge takes no right: there the function is what is missing
    await expectLater(space.issueMyBadge('ws-1'), _refuses(DkCode.dkg01));
  });

  test('taking away, ending and what is open already go on', () async {
    final space = _space(WorkspaceFeature.values.toSet())
      ..conversations.add(Conversation(
          id: 'direct', kind: ConversationKind.direct, otherMemberId: 'member-2', lastAt: kTestNow));
    await space.setCoOwner('member-2', CoOwnerStatus.none);
    await space.setManagedAccess('member-2', ManagedAccess.unnarrowed);
    await space.setMemberKiosk('member-2', isKiosk: false);
    await space.updateManagedIdentity('member-2', _someone);
    await space.leaveConversation('open');
    expect(await space.openDirectConversation('ws-1', otherMemberId: 'member-2'), 'direct');
  });

  test('the badge of the Demo is armed only while badge sign-in is on, and disarmed always', () async {
    final demo = DemoFixture.build();
    final flags = demo.workspaces.workspaces.first.featureFlags;
    void set({required bool on}) => demo.workspaces.workspaces[0] = demo.workspaces.workspaces.first.copyWith(
        featureFlags: {...flags, 'kioskMode': true, 'nfcBadges': true, 'qrBadges': true, 'badgeSignIn': on});
    set(on: true);
    await demo.auth.setBadgeAuthEnabled(badgeId: 'b', enabled: true);
    set(on: false);
    await expectLater(
        demo.auth.setBadgeAuthEnabled(badgeId: 'b', enabled: true), _refuses(DkCode.dkg01, '{"feature":"badgeSignIn"}'));
    await demo.auth.setBadgeAuthEnabled(badgeId: 'b', enabled: false);
  });

  test('a message of the Demo is not forwarded into a conversation of the space while members do not write', () async {
    final demo = DemoFixture.build();
    final first = demo.workspaces.workspaces.first;
    demo.workspaces.workspaces[0] =
        first.copyWith(featureFlags: {...first.featureFlags, 'memberNotifications': false});
    Future<String> forward(MessageContextKind into) => demo.messenger
        .forward(kind: MessageKind.values.first, messageId: 'none', targetKind: into, targetId: 'elsewhere');
    await expectLater(forward(MessageContextKind.space), _refuses(DkCode.dkg01, '{"feature":"memberNotifications"}'));
    await expectLater(forward(MessageContextKind.account), completes);
  });
}
