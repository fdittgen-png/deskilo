// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The workspace code screen: member and single-use admin invites, and a
// validated new workspace ID.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/invite_uri.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/settings_sections.dart';
import '../../helpers/which_me.dart';

Future<FakeWorkspaceRepository> pumpWorkspaceCode(WidgetTester tester) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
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
  // The sectioned settings list (#188) pushes this last admin entry below
  // the 800×600 fold; scrollUntilVisible stops once the tile is BUILT
  // (cache extent), ensureVisible finishes the job.
  await tester.scrollUntilVisible(
    find.text('Workspace ID & QR'),
    100,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.ensureVisible(find.text('Workspace ID & QR'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Workspace ID & QR'));
  await tester.pumpAndSettle();
  return workspace;
}

void main() {
  testWidgets('owner sees the workspace QR and the current ID',
      (tester) async {
    await pumpWorkspaceCode(tester);

    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('GOODCODE22'), findsOneWidget);
  });

  testWidgets('the member QR URL carries the user role', (tester) async {
    await pumpWorkspaceCode(tester);

    final qr = tester.widget<QrImageView>(find.byType(QrImageView));
    final uri = Uri.parse(qr.semanticsLabel);
    expect(uri.queryParameters['role'], 'user');
    expect(uri.queryParameters['code'], 'GOODCODE22');
    // #1652 — the QR names the server it was issued on.
    final read = InvitationReader.read(qr.semanticsLabel);
    expect(read.version, 2);
    expect(read.target, isNotNull);
  });

  testWidgets('owner switches to the admin invite — a PERSONAL single-use '
      'code is minted (#319), role in the QR URL, no ID editing',
      (tester) async {
    final workspace = await pumpWorkspaceCode(tester);

    await tester.tap(find.text('Administrator invite'));
    await tester.pumpAndSettle();

    final minted = workspace.mintedInvitations.single;
    expect(minted.isAdmin, isTrue);
    final qr = tester.widget<QrImageView>(find.byType(QrImageView));
    final uri = Uri.parse(qr.semanticsLabel);
    expect(uri.queryParameters['role'], 'admin');
    expect(uri.queryParameters['code'], minted.code);
    expect(find.text(minted.code), findsOneWidget);
    expect(find.text('Change workspace ID'), findsNothing);
  });

  testWidgets('each "New admin code" tap mints another single-use '
      'invitation', (tester) async {
    final workspace = await pumpWorkspaceCode(tester);

    await tester.tap(find.text('Administrator invite'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('admin-invite-new')));
    await tester.tap(find.byKey(const ValueKey('admin-invite-new')));
    await tester.pumpAndSettle();

    expect(workspace.mintedInvitations, hasLength(2));
    expect(
      find.text(workspace.mintedInvitations.last.code),
      findsOneWidget,
    );
  });

  testWidgets('no owner invite exists — only member and admin segments',
      (tester) async {
    await pumpWorkspaceCode(tester);

    expect(find.text('Member invite'), findsOneWidget);
    expect(find.text('Administrator invite'), findsOneWidget);
    expect(find.text('Owner invite'), findsNothing);
  });

  /// Goes to the field of a new ID: the menu of the page, its line, and yes to the question what that ends.
  Future<void> askForNewId(WidgetTester tester) async {
    for (final step in const ['workspace-code-more', 'workspace-code-edit', 'workspace-code-change-go']) {
      await tester.tap(find.byKey(ValueKey(step)));
      await tester.pumpAndSettle();
    }
  }

  testWidgets('owner sets a new alphanumeric ID', (tester) async {
    final workspace = await pumpWorkspaceCode(tester);

    await askForNewId(tester);
    await tester.enterText(find.byType(TextField), 'KRAFTWERK7');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(workspace.workspaces.single.inviteCode, 'KRAFTWERK7');
    expect(find.text('KRAFTWERK7'), findsOneWidget);
  });

  testWidgets('a too-short ID is rejected with the explanation',
      (tester) async {
    final workspace = await pumpWorkspaceCode(tester);

    await askForNewId(tester);
    await tester.enterText(find.byType(TextField), 'AB');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(workspace.workspaces.single.inviteCode, 'GOODCODE22');
    expect(find.textContaining('4–20 letters or digits'), findsOneWidget);
  });

  testWidgets('workers get no workspace-code entry in settings',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..myMember = const Member(
        id: 'member-1',
        workspaceId: 'ws-1',
        userId: 'user-1',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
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

    expect(find.text('Workspace ID & QR'), findsNothing);
  });

  testWidgets('onboarding join mode offers the QR scan button',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(
          workspace: FakeWorkspaceRepository(),
        ), newMe()],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tapWayToAPlace(tester, 'join');

    expect(find.text('Scan QR code'), findsOneWidget);
  });
}
