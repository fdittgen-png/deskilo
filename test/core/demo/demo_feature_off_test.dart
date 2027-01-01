// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo refuses what the server refuses while a function is switched off: with the same code, the same detail, and
// after the right was asked. What takes away or ends goes on working.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_workspace_templates.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/directory/domain/messenger_kinds.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/reservations/domain/reservation_refusal.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';
import 'package:deskilo/features/workspace/domain/conversation.dart';
import 'package:deskilo/features/workspace/domain/managed_access.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _someone = PersonalInfo(firstName: 'Ada', lastName: 'Lovelace');
const _named = ManagedAccess(memberIds: {'member-2'}, narrowed: true);

const _site = Site(id: 'new', workspaceId: 'ws-1', name: 'Annex');

const _other = Member(
  id: 'member-2', workspaceId: 'ws-1', userId: 'user-2', isAdmin: false, isOwner: false, status: MemberStatus.active);

/// A business where every function is on, or only those besides [off].
FakeWorkspaceRepository _space([Set<WorkspaceFeature> off = const {}]) => FakeWorkspaceRepository.withWorkspace(
      featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: !off.contains(f)},
    )
      ..otherMembers.add(_other)
      ..templates.add(const WorkspaceTemplate(id: 'mine', key: 'mine', name: 'Mine', ownerWorkspaceId: 'ws-1'))
      ..conversations.add(Conversation(id: 'open', kind: ConversationKind.group, title: 'Team', lastAt: kTestNow));

typedef _Act = Future<Object?> Function(FakeWorkspaceRepository space);

/// What the server refuses while the function is off, by function.
final Map<WorkspaceFeature, Map<String, _Act>> _refused = {
  WorkspaceFeature.managedProfiles: {'create_managed_member': (s) => s.createManagedMember('ws-1', _someone, requestId: 'r-1')},
  WorkspaceFeature.managedProfileAccess: {
    'create_managed_member with names': (s) => s.createManagedMember('ws-1', _someone, access: _named, requestId: 'r-2'),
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
  WorkspaceFeature.multiSite: {
    'upsert_site': (s) => s.upsertSite('ws-1', _site, isNew: true),
    'set_member_home_site': (s) => s.setMemberHomeSite('member-2', 'site-1').then((_) => null),
  },
  WorkspaceFeature.workspaceVocabulary: {
    'set_workspace_lexicon_term': (s) => s.setLexiconTerm('ws-1', 'en', 'desk', 'Bench').then((_) => null),
  },
  WorkspaceFeature.environmentPairs: {'create_workspace_twin': (s) => s.createWorkspaceTwin('ws-1')},
  WorkspaceFeature.workspaceLibrary: {
    'save_workspace_as_template': (s) => s.saveWorkspaceAsTemplate('ws-1', key: 'house', name: 'House'),
    'grant_workspace_template': (s) => s.grantWorkspaceTemplate('mine', 'ada@example.org').then((_) => null),
    'grant_workspace_template_business': (s) =>
        demoTemplateSharing(s).shareWithBusiness('mine', 'demo-linked-roaster').then((_) => null),
    'grant_workspace_template_organisation': (s) =>
        demoTemplateSharing(s).shareWithOrganisation('mine', 'demo-organisation').then((_) => null),
    'set_workspace_template_visibility': (s) =>
        s.setWorkspaceTemplateVisibility('mine', TemplateVisibility.public).then((_) => null),
  },
  WorkspaceFeature.levelBooking: {
    'set_member_level_permission': (s) => s.setMemberLevelPermission('member-2', allowed: true).then((_) => null),
  },
  WorkspaceFeature.workingHours: {
    'set_booking_rule, the hours': (s) => s.setWorkHours('ws-1', WorkHours.defaults).then((_) => null),
  },
  WorkspaceFeature.bookingPolicies: {
    'set_booking_rule, a switch': (s) =>
        s.setBookingPolicy('ws-1', BookingPolicies.allowPastBookingsKey, enabled: true).then((_) => null),
    'set_booking_rule, a limit': (s) =>
        s.setBookingLimit('ws-1', BookingPolicies.advanceHorizonDaysKey, 30).then((_) => null),
    'set_booking_rule, bookings at once': (s) => s.setSimultaneousReservations('ws-1', 2).then((_) => null),
    'set_booking_rule, outside the hours': (s) => s.setOutsideHoursMode('ws-1', OutsideHoursMode.off).then((_) => null),
    'set_booking_rule, the legend': (s) => s.setLegendProfile('ws-1', LegendProfile.values.last).then((_) => null),
  },
  WorkspaceFeature.publicHolidays: {
    'generate_closure_days': (s) => s.generateClosureDays('ws-1', country: 'DE', year: 2026, apply: true),
  },
};

/// The functions of the places and of the space whose refused acts all ask a right first.
const _placesAndSpace = {
  WorkspaceFeature.workspaceVocabulary, WorkspaceFeature.environmentPairs, WorkspaceFeature.workspaceLibrary,
  WorkspaceFeature.levelBooking, WorkspaceFeature.workingHours, WorkspaceFeature.bookingPolicies,
  WorkspaceFeature.publicHolidays,
};

/// The Demo with [features] switched off in its first business.
DemoFixture _demoWithout(Set<WorkspaceFeature> features) {
  final demo = DemoFixture.build();
  final first = demo.workspaces.workspaces.first;
  demo.workspaces.workspaces[0] = first.copyWith(
      featureFlags: {...first.featureFlags, for (final f in WorkspaceFeature.values) f.dbKey: !features.contains(f)});
  return demo;
}

/// A booking refused because [feature] is off, in the shape the pages read.
Matcher _refusesBooking(WorkspaceFeature feature) => throwsA(isA<ReservationRefused>().having(
    (e) => e.cause, 'cause',
    isA<PostgrestException>()
        .having((e) => e.code, 'code', DkCode.dkg01)
        .having((e) => e.details, 'details', '{"feature":"${feature.dbKey}"}')));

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
      WorkspaceFeature.multiSite, ..._placesAndSpace,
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
      _refused[WorkspaceFeature.multiSite]!.values.first,
      for (final feature in _placesAndSpace) ..._refused[feature]!.values,
    ]) {
      await expectLater(act(space), _refuses(DkCode.dkn01));
    }
    // one's own badge and one's own home site take no right: there the function is what is missing
    await expectLater(space.issueMyBadge('ws-1'), _refuses(DkCode.dkg01));
    await expectLater(space.setMemberHomeSite('member-2', 'site-1'), _refuses(DkCode.dkg01));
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
    // the places and the space
    await space.setMemberHomeSite('member-2', null);
    await space.upsertSite('ws-1', _site);
    await space.deleteSite('new');
    await space.setLexiconTerm('ws-1', 'en', 'desk', null);
    await space.setMemberLevelPermission('member-2', allowed: false);
    await space.resetWorkHoursToDefault('ws-1');
    await space.generateClosureDays('ws-1', country: 'DE', year: 2026);
    await space.setWorkspaceTemplateVisibility('mine', TemplateVisibility.private);
    await space.revokeWorkspaceTemplateGrant('mine', 'ada@example.org');
    await demoTemplateSharing(space).withdraw('mine', 'given-demo-linked-roaster');
    await space.deleteWorkspaceTemplate('mine');
  });

  test('a repeat, a seat for somebody else, a request for deletion and a site of a level are refused in the Demo', () async {
    final off = {
      WorkspaceFeature.seriesBooking, WorkspaceFeature.bookForOthers, WorkspaceFeature.deletionRequests,
      WorkspaceFeature.multiSite, WorkspaceFeature.deployments,
    };
    final demo = _demoWithout(off);
    final space = demo.space(DemoSpaceKey.home);
    final from = demo.seededAt.add(const Duration(days: 40));
    final to = from.add(const Duration(hours: 1));
    final seat = space.floorPlan.seats.first.id;
    final booked = space.reservations.reservations.first.id;
    await expectLater(
        space.reservations.createSeries(workspaceId: 'ws-1', seatId: seat, firstStart: from, firstEnd: to,
            pattern: SeriesPattern.weekly, until: from.add(const Duration(days: 14))),
        _refusesBooking(WorkspaceFeature.seriesBooking));
    await expectLater(
        space.reservations.convertToSeries(booked, start: from, end: to, pattern: SeriesPattern.weekly, until: to),
        _refusesBooking(WorkspaceFeature.seriesBooking));
    final other = space.workspaces.otherMembers.firstWhere((m) => m.status == MemberStatus.active).id;
    await expectLater(
        space.reservations.createFor(
            workspaceId: 'ws-1', subjectMemberId: other, seatId: seat, startsAt: from, endsAt: to),
        _refusesBooking(WorkspaceFeature.bookForOthers));
    await expectLater(
        space.events.requestReservationDeletion(booked), _refuses(DkCode.dkg01, '{"feature":"deletionRequests"}'));
    final level = space.floorPlan.levels.first.id;
    await expectLater(space.floorPlan.setLevelSite(level, 'site-1'), _refuses(DkCode.dkg01, '{"feature":"multiSite"}'));
    await space.floorPlan.setLevelSite(level, null);
    await expectLater(
        demo.deployments.deploy('ws-1', 'ws-1', const ['tariffs']), _refuses(DkCode.dkg01, '{"feature":"deployments"}'));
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
