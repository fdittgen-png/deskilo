// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "From now on Ana or you decide each other's bills.": said once, when a second person gets the right while the app is
// open. Nothing for a business that already had two, for one without purchases, and nothing again for a third person.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_event_repository.dart';
import '../helpers/mock_providers.dart';

/// An owner, who may approve the bills.
Member _owner(String id, {String? user}) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: user ?? 'user-$id',
  isAdmin: true,
  isOwner: true,
  status: MemberStatus.active,
);

Future<FakeWorkspaceRepository> _pump(WidgetTester tester, {List<Member> others = const [], bool purchases = true}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'purchases': purchases})
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana', 'member-3': 'Bo'}
    ..otherMembers.addAll(others);
  final roles = FakeWorkspaceRoles();
  final events = FakeEventRepository()..decider = () => workspace.myMember;
  wireEventPeople(events, workspace, roles, 'ws-1', () => 'member-1');
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(events: events, workspace: workspace, roles: roles),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return workspace;
}

/// The members changed: what the feed of changes would do.
Future<void> _changed(WidgetTester tester) async {
  ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).invalidate(workspaceMembersProvider);
  await tester.pumpAndSettle();
}

final _notice = find.textContaining('decide each other');

void main() {
  testWidgets('a second person is named once', (tester) async {
    final workspace = await _pump(tester);
    expect(_notice, findsNothing);

    // invited, without a login yet: nothing changes
    workspace.otherMembers.add(_owner('member-2', user: ''));
    await _changed(tester);
    expect(_notice, findsNothing);

    workspace.otherMembers[0] = _owner('member-2');
    await _changed(tester);
    expect(find.text("From now on Ana or you decide each other's bills."), findsOneWidget);

    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
    workspace.otherMembers.add(_owner('member-3'));
    await _changed(tester);
    expect(_notice, findsNothing, reason: 'the reader was not alone any more');
  });

  testWidgets('nothing where the business keeps no purchases', (tester) async {
    final workspace = await _pump(tester, purchases: false);
    workspace.otherMembers.add(_owner('member-2'));
    await _changed(tester);
    expect(_notice, findsNothing);
  });
}
