// SPDX-License-Identifier: AGPL-3.0-or-later
//
// New-member validation (0052): a join lands PENDING — the member waits
// on the approval screen (workspace name only) until owner/admins
// confirm through the members sheet or the events quorum; single-use
// invitation codes are refused on a second redeem (0051).
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/presentation/screens/pending_approval_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';
import '../../helpers/which_me.dart';

void main() {
  testWidgets(
      'a join lands pending: the waiting screen locks the app, showing '
      'the workspace name and a re-check button', (tester) async {
    final workspace = FakeWorkspaceRepository()..joinsArePending = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(workspace: workspace), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Fresh user: onboarding → join.
    await tapWayToAPlace(tester, 'join');
    await tester.enterText(find.byType(TextFormField).first, 'GOODCODE22');
    await tester.tap(find.byKey(const ValueKey('invitation-review-button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('invitation-join')));
    await tester.tap(find.byKey(const ValueKey('invitation-join')));
    await tester.pumpAndSettle();

    expect(find.byType(PendingApprovalScreen), findsOneWidget);
    expect(find.text('Joined Space'), findsWidgets);
    expect(find.byKey(const ValueKey('pending-refresh')), findsOneWidget);
    // Locked: no shell around the waiting room.
    expect(find.byType(ShellBottomBar), findsNothing);

    // Once the membership is approved, re-checking releases the lock.
    workspace.myMember =
        workspace.myMember.copyWith(status: MemberStatus.active);
    await tester.tap(find.byKey(const ValueKey('pending-refresh')));
    await tester.pumpAndSettle();
    expect(find.byType(PendingApprovalScreen), findsNothing);
    expect(find.byType(ShellBottomBar), findsOneWidget);
  });

  testWidgets(
      'a single-use invitation code is refused on the second redeem '
      '(0051)', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    final code = await workspace.createInvitation('ws-1', isAdmin: false);

    await workspace.joinWorkspace(code);
    expect(
      () => workspace.joinWorkspace(code),
      throwsA(isA<StateError>()),
    );
  });

  for (final approve in [true, false]) {
  testWidgets(
      'the members sheet ${approve ? "approves" : "refuses with a comment"} a pending member through the RPC', (tester) async {
    tester.view.physicalSize = const Size(800, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..memberNames = {'member-1': 'Flo', 'member-2': 'Nova'}
      ..otherMembers.add(
        const Member(
          id: 'member-2',
          workspaceId: 'ws-1',
          userId: 'user-2',
          isAdmin: false,
          isOwner: false,
          status: MemberStatus.pending,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(workspace: workspace), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await showWorkspaceSettings(tester);
    await tester.tap(find.text('Members & plans'));
    await tester.pumpAndSettle();

    // The row marks the pending state.
    expect(find.text('Pending'), findsOneWidget);

    await tester.tap(find.text('Nova'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(approve ? 'Approve membership' : 'Reject membership'));
    await tester.pumpAndSettle();
    if (!approve) {
      await tester.enterText(find.byKey(const ValueKey('application-decision-comment')), 'No desks this month.');
      await tester.tap(find.widgetWithText(FilledButton, 'Reject membership'));
      await tester.pumpAndSettle();
      expect(workspace.joinComments['member-2'], 'No desks this month.');
    }

    expect(workspace.joinDecisions['member-2'], approve);
    expect(
      workspace.otherMembers.single.status,
      approve ? MemberStatus.active : MemberStatus.exited,
    );
  });
  }

  testWidgets('the validation rules screen lists the New member domain',
      (tester) async {
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await showWorkspaceSettings(tester);
    await tester.scrollUntilVisible(
      find.text('Validation rules'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Validation rules'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Validation rules'));
    await tester.pumpAndSettle();

    // #1221 — the rules are grouped by the process they interrupt, so
    // "New member" sits under People and Money comes first. Scroll to
    // it rather than assume a position.
    await tester.scrollUntilVisible(
      find.text('New member'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('New member'), findsOneWidget);
  });
}
