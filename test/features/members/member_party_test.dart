// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The members page keeps people, devices and companies apart: each entry that
// is not a person says what it is, and the list filters by party -- chips on
// the table at the desk and on the phone's cards.
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/member_party.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart';

const _person = Member(
  id: 'member-2',
  workspaceId: 'ws-1',
  userId: 'user-2',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

const _tablet = Member(
  id: 'member-3',
  workspaceId: 'ws-1',
  userId: 'user-3',
  isAdmin: false,
  isOwner: false,
  isKiosk: true,
  status: MemberStatus.active,
);

const _company = Member(
  id: 'member-4',
  workspaceId: 'ws-1',
  userId: '',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
  customerCapacity: 'business',
  managedIdentity: PersonalInfo(company: 'Studio Nord'),
  managedName: 'Studio Nord',
);

Future<void> _open(WidgetTester tester, Size size) async {
  final space = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {for (final f in WorkspaceFeature.values) f.name: true},
  )
    ..otherMembers.addAll([_person, _tablet, _company])
    ..memberNames.addAll({'member-2': 'Ana Silva', 'member-3': 'Front desk tablet', 'member-4': 'Studio Nord'});
  await pumpRoute(
    tester,
    '/members',
    size: size,
    overrides: [
      ...standardTestOverrides(workspace: space),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
    ],
  );
}

void main() {
  group('partyOf', () {
    test('a kiosk is a device, a managed business profile without a person name is a company', () {
      expect(partyOf(_person), MemberParty.person);
      expect(partyOf(_tablet), MemberParty.device);
      expect(partyOf(_company), MemberParty.company);
    });

    test('a managed profile that names a person stays a person, whatever its capacity', () {
      final sole = _company.copyWith(
        managedIdentity: const PersonalInfo(firstName: 'Zoé', lastName: 'Martin', company: 'ZM Conseil'),
      );
      expect(partyOf(sole), MemberParty.person);
      expect(partyOf(_company.copyWith(customerCapacity: null, managedIdentity: PersonalInfo.empty)),
          MemberParty.person);
    });
  });

  testWidgets('at the desk: the device and the company say what they are, and the party chips filter', (tester) async {
    await _open(tester, const Size(1440, 900));
    String party(String id) => tester.widget<Text>(find.byKey(ValueKey('member-party-$id'))).data!;
    expect(party('member-3'), 'Device');
    expect(party('member-4'), 'Company');
    expect(find.byKey(const ValueKey('member-party-member-2')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('records-chip-party-device')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('records-row-member-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('records-row-member-2')), findsNothing);
    expect(find.byKey(const ValueKey('records-row-member-4')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('records-chip-party-person')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('records-row-member-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('records-row-member-3')), findsNothing);
    expect(find.byKey(const ValueKey('records-row-member-4')), findsNothing);
  });

  testWidgets('on a phone: the records table as cards, filtered by party with its chips, the company named as one',
      (tester) async {
    await _open(tester, const Size(390, 844));
    // the lines above the list take part of the first screen, and cards are built as they are scrolled to
    Future<void> further() async {
      await tester.drag(find.byKey(const ValueKey('members-member-kiosk-label-member-2')), const Offset(0, -200));
      await tester.pumpAndSettle();
    }

    // #5271 -- the kit's records table: cards on a phone
    await further();
    expect(find.byKey(const ValueKey('records-card-member-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('records-row-member-3')), findsNothing);
    expect(find.text('Company'), findsOneWidget);
    expect(find.byKey(const ValueKey('members-member-kiosk-label-member-3')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('records-chip-party-company')));
    await tester.tap(find.byKey(const ValueKey('records-chip-party-company')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('members-member-kiosk-label-member-4')), findsOneWidget);
    expect(find.byKey(const ValueKey('members-member-kiosk-label-member-2')), findsNothing);
    expect(find.byKey(const ValueKey('members-member-kiosk-label-member-3')), findsNothing);

    // the chip again shows every member
    await tester.ensureVisible(find.byKey(const ValueKey('records-chip-party-company')));
    await tester.tap(find.byKey(const ValueKey('records-chip-party-company')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('members-member-kiosk-label-member-2')), findsOneWidget);
    await further();
    expect(find.byKey(const ValueKey('members-member-kiosk-label-member-3')), findsOneWidget);
  });

  testWidgets('at the desk the members are a table beside which a member opens, never the phone\'s cards',
      (tester) async {
    await _open(tester, const Size(1440, 900));
    expect(find.byKey(const ValueKey('records-row-member-2')), findsOneWidget);
    expect(find.byKey(const ValueKey('records-card-member-2')), findsNothing);
    expect(find.byKey(const ValueKey('members-member-kiosk-label-member-2')), findsNothing);
  });
}
