// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who changes a plan and pauses a membership beside the members' table of a wide window: whoever manages members, and
// nobody pauses an owner there.
import 'package:deskilo/app/desk_members/member_plan_tab.dart';
import 'package:deskilo/app/desk_members/members_desk.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// An active member of the business, its owner when [owner].
Member _member(String id, {bool owner = false}) =>
    Member(id: id, workspaceId: 'ws-1', userId: 'u-$id', isAdmin: owner, isOwner: owner, status: MemberStatus.active);

void main() {
  testWidgets('the plan is changed by who manages members, and an owner is not paused', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final (rights, owner, change, pause) in [
      (<WorkspacePermission>{WorkspacePermission.manageMembers}, false, true, true),
      (<WorkspacePermission>{WorkspacePermission.manageMembers}, true, true, false),
      (<WorkspacePermission>{}, false, false, false),
    ]) {
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: [workspaceRepositoryProvider.overrideWithValue(FakeWorkspaceRepository.withWorkspace())],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: MemberPlanTab(member: _member('m', owner: owner), rights: membersDeskRights(_member('me'), rights)),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final reason = '$rights owner $owner';
      expect(find.byKey(const ValueKey('member-plan-change')), change ? findsOneWidget : findsNothing, reason: reason);
      expect(find.byKey(const ValueKey('member-plan-pause')), pause ? findsOneWidget : findsNothing, reason: reason);
    }
  });
}
