// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2085 — where a role is given, and what it gives.
//
// The invariants a person relies on:
//   * a member's page has ONE Roles section, and "Add a role" there gives
//     the workspace's own roles at once and asks for the Administrator
//     role through the validation quorum;
//   * a role somebody cannot give is shown with the reason, never as a
//     button that fails: nobody gives one to themselves, and a delegate
//     gives only what they hold;
//   * the role's editor lists the members holding it and gives it too;
//   * "What you can do here" lists what each role adds;
//   * with the flag off, the page keeps its single Administrator row.
import 'dart:async';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/core/ui/kit/read_only_chip.dart';
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/workspace/domain/access_summary.dart';
import 'package:deskilo/features/workspace/domain/invite_uri.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_role.dart';
import 'package:deskilo/features/workspace/presentation/screens/roles_of_space_screen.dart';
import 'package:deskilo/features/workspace/presentation/screens/roles_screen.dart';
import 'package:deskilo/features/workspace/presentation/screens/what_you_can_do_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/invite_roles_picker.dart';
import 'package:deskilo/features/workspace/presentation/widgets/invite_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/member_roles_card.dart';
import 'package:deskilo/features/workspace/presentation/widgets/role_editor_sheet.dart';
import 'package:deskilo/features/workspace/presentation/widgets/role_holders_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Member _member(String id, {bool admin = false, bool owner = false}) => Member(
      id: id,
      workspaceId: 'ws-1',
      userId: 'user-$id',
      isAdmin: admin,
      isOwner: owner,
      status: MemberStatus.active,
    );

const _treasurer = WorkspaceRole(
  id: 'role-t',
  key: 'tresorier',
  names: {'en': 'Treasurer'},
  permissions: {
    WorkspacePermission.viewFinances,
    WorkspacePermission.issueInvoices,
  },
  sortOrder: 1,
);

// #2085 PR3 — the built-in Administrator row every workspace carries.
const _administrator = WorkspaceRole(
  id: 'role-a',
  key: 'admin',
  names: {'en': 'Administrator'},
  builtin: true,
);

/// A business whose answer to a role change is lost while [loses]; the request is there.
class _LostRoleChange extends FakeWorkspaceRepository {
  _LostRoleChange(Map<String, dynamic> flags) : super.withWorkspace(featureFlags: flags);

  bool loses = true;
  final ids = <String>[];

  @override
  Future<void> requestRoleChange(
    String workspaceId, {
    required String memberId,
    required bool makeAdmin,
    required String requestId,
  }) async {
    ids.add(requestId);
    await super.requestRoleChange(workspaceId, memberId: memberId, makeAdmin: makeAdmin, requestId: requestId);
    if (loses) throw TimeoutException('the answer is lost');
  }
}

({FakeWorkspaceRepository workspace, FakeWorkspaceRoles roles}) _seed({
  FakeWorkspaceRepository Function(Map<String, dynamic> flags)? made,
  bool viewerOwner = true,
  Map<String, dynamic> flags = const {'customRoles': true},
  Map<String, dynamic> rolePermissions = const {},
}) {
  final workspace = (made?.call(flags) ?? FakeWorkspaceRepository.withWorkspace(featureFlags: flags))
    ..myMember = _member('me', owner: viewerOwner, admin: viewerOwner)
    ..otherMembers.addAll([_member('ben'), _member('cara')])
    ..memberNames = {'me': 'Flo', 'ben': 'Ben', 'cara': 'Cara'};
  if (rolePermissions.isNotEmpty) {
    workspace.workspaces[0] =
        workspace.workspaces[0].copyWith(rolePermissions: rolePermissions);
  }
  final roles = FakeWorkspaceRoles()
    ..callerMemberId = 'me'
    ..roles.addAll([_administrator, _treasurer]);
  return (workspace: workspace, roles: roles);
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  required FakeWorkspaceRepository workspace,
  required FakeWorkspaceRoles roles,
}) async {
  tester.view.physicalSize = const Size(800, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(tester, home, overrides: standardTestOverrides(
        timeZoneMode: TimeZoneMode.device,
        workspace: workspace,
        roles: roles,
      ));
  await tester.pumpAndSettle();
}

Future<void> _openAddSheet(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(MemberRolesCard.addKey));
  await tester.tap(find.byKey(MemberRolesCard.addKey));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the owner gives a role on the member page; it takes effect at '
      'once and is taken back the same way', (tester) async {
    final s = _seed();
    await _pump(tester, const MemberPage(memberId: 'ben'),
        workspace: s.workspace, roles: s.roles);

    expect(find.byKey(MemberRolesCard.cardKey), findsOneWidget);
    // Everybody holds exactly one mandatory base role: Ben is a User.
    expect(find.byKey(MemberRolesCard.baseRoleKey), findsOneWidget);
    expect(find.descendant(of: find.byKey(MemberRolesCard.baseRoleKey), matching: find.text('User')), findsOneWidget);
    expect(find.byKey(MemberRolesCard.baseRoleNoteKey), findsOneWidget);
    // The old single row is gone: the card is the one place.
    expect(find.byKey(const ValueKey('member-page-role')), findsNothing);

    await _openAddSheet(tester);
    expect(find.text('Give a role to Ben'), findsOneWidget);
    expect(find.text('Takes effect once validated.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('role-assign-tresorier')));
    await tester.pumpAndSettle();

    expect(s.roles.assignments['role-t'], ['ben']);
    expect(find.byKey(MemberRolesCard.chipKeyFor('tresorier')), findsOneWidget);
    expect(find.text('Role given.'), findsOneWidget);

    final chip = tester
        .widget<InputChip>(find.byKey(MemberRolesCard.chipKeyFor('tresorier')));
    chip.onDeleted!();
    await tester.pumpAndSettle();
    expect(s.roles.assignments['role-t'], isEmpty);
    expect(find.byKey(MemberRolesCard.chipKeyFor('tresorier')), findsNothing);
  });

  testWidgets('the Administrator role asked for again after a lost answer is one request', (tester) async {
    final s = _seed(made: _LostRoleChange.new);
    final workspace = s.workspace as _LostRoleChange;
    await _pump(tester, const MemberPage(memberId: 'ben'), workspace: workspace, roles: s.roles);
    Future<void> ask() async {
      await _openAddSheet(tester);
      await tester.tap(find.byKey(const ValueKey('role-assign-administrator')));
      await tester.pumpAndSettle();
    }

    await ask();
    expect(find.textContaining('it is recorded only once'), findsOneWidget);
    workspace.loses = false;
    await ask();
    expect(workspace.ids, hasLength(2));
    expect(workspace.ids.toSet(), hasLength(1));
    // answered: asked for once more it is a request of its own
    await ask();
    expect(workspace.ids.toSet(), hasLength(2));
  });

  testWidgets('the Administrator role goes through the validation quorum',
      (tester) async {
    final s = _seed();
    await _pump(tester, const MemberPage(memberId: 'ben'),
        workspace: s.workspace, roles: s.roles);
    await _openAddSheet(tester);
    await tester.tap(find.byKey(const ValueKey('role-assign-administrator')));
    await tester.pumpAndSettle();
    expect(s.workspace.lastRoleChange, ('ws-1', 'ben', true));
    expect(find.text('Role change sent for validation.'), findsOneWidget);
  });

  testWidgets('on my own page nobody gives me a role, not even me',
      (tester) async {
    final s = _seed();
    await _pump(tester, const MemberPage(memberId: 'me'),
        workspace: s.workspace, roles: s.roles);
    expect(find.byKey(MemberRolesCard.cardKey), findsOneWidget);
    expect(find.byKey(MemberRolesCard.addKey), findsNothing);
    expect(find.text('You cannot give a role to yourself.'), findsOneWidget);
    expect(find.text('What you can do here'), findsOneWidget);
  });

  testWidgets('a delegate who manages roles sees why a role holding more '
      'than they do is not theirs to give', (tester) async {
    final s = _seed(
      viewerOwner: false,
      rolePermissions: const {
        'member': ['manageRoles', 'viewFinances', 'manageMembers'],
      },
    );
    await _pump(tester, const MemberPage(memberId: 'ben'),
        workspace: s.workspace, roles: s.roles);
    await _openAddSheet(tester);
    final tile = tester.widget<ListTile>(
        find.byKey(const ValueKey('role-assign-tresorier')));
    expect(tile.enabled, isFalse);
    expect(
      find.text('This role can do things you cannot, so only the owner '
          'gives it.'),
      findsOneWidget,
    );
    // The Administrator role is the owner's to ask for.
    expect(
      tester
          .widget<ListTile>(
              find.byKey(const ValueKey('role-assign-administrator')))
          .enabled,
      isFalse,
    );
    await tester.tap(find.byKey(const ValueKey('role-assign-tresorier')),
        warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(s.roles.assignments['role-t'], isNull);
  });

  testWidgets('with the flag off the page keeps its single Administrator row',
      (tester) async {
    final s = _seed(flags: const {'customRoles': true, 'roleAssignment': false});
    await _pump(tester, const MemberPage(memberId: 'ben'),
        workspace: s.workspace, roles: s.roles);
    expect(find.byKey(MemberRolesCard.cardKey), findsNothing);
    expect(find.byKey(const ValueKey('member-page-role')), findsOneWidget);
    expect(find.text('Give the Administrator role'), findsOneWidget);
  });

  testWidgets("the role's editor lists who holds it and gives it too",
      (tester) async {
    final s = _seed();
    s.roles.assignments['role-t'] = ['cara'];
    await _pump(tester, const RolesOfSpaceScreen(),
        workspace: s.workspace, roles: s.roles);
    await tester.tap(find.byKey(RolesOfSpaceScreen.rowKeyFor('tresorier')));
    await tester.pumpAndSettle();

    expect(find.text('Members in this role'), findsOneWidget);
    expect(find.byKey(RoleHoldersSection.holderKeyFor('cara')), findsOneWidget);

    await tester.ensureVisible(find.byKey(RoleHoldersSection.addKey));
    await tester.tap(find.byKey(RoleHoldersSection.addKey));
    await tester.pumpAndSettle();
    // Never yourself: the owner is not offered.
    expect(find.byKey(const ValueKey('role-holder-pick-me')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('role-holder-pick-ben')));
    await tester.pumpAndSettle();
    expect(s.roles.assignments['role-t'], ['cara', 'ben']);
    expect(find.byKey(RoleHoldersSection.holderKeyFor('ben')), findsOneWidget);
  });

  testWidgets('"What you can do here" lists what each role adds',
      (tester) async {
    final s = _seed(viewerOwner: false);
    s.roles.assignments['role-t'] = ['me'];
    await _pump(tester, const WhatYouCanDoScreen(),
        workspace: s.workspace, roles: s.roles);
    expect(find.text('What you can do here'), findsOneWidget);
    expect(
      find.byKey(WhatYouCanDoScreen.sourceKeyFor(
          AccessSourceKind.role, 'tresorier')),
      findsOneWidget,
    );
    expect(find.text('From the role Treasurer'), findsOneWidget);
    expect(find.text('View workspace finances'), findsOneWidget);
    expect(find.text('Issue invoices & match payments'), findsOneWidget);
  });

  testWidgets('a member without a role reads that they are a member, '
      'nothing more', (tester) async {
    final s = _seed(viewerOwner: false);
    // A real workspace starts with an empty matrix: nothing is held by default.
    s.workspace.workspaces[0] =
        s.workspace.workspaces[0].copyWith(rolePermissions: const {});
    await _pump(tester, const WhatYouCanDoScreen(),
        workspace: s.workspace, roles: s.roles);
    expect(find.text('Nothing more than a member.'), findsOneWidget);
  });

  testWidgets('the owner renames the Administrator, and every page reads the '
      'new name', (tester) async {
    final s = _seed();
    s.workspace.otherMembers
      ..removeWhere((m) => m.id == 'ben')
      ..add(_member('ben', admin: true));
    await _pump(tester, const RolesScreen(),
        workspace: s.workspace, roles: s.roles);
    // The matrix is long: the Administrator card is built once reached.
    await tester.scrollUntilVisible(
        find.byKey(RolesScreen.renameAdministratorKey), 400);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(RolesScreen.renameAdministratorKey));
    await tester.pumpAndSettle();
    expect(find.byKey(RoleEditorSheet.builtInNoteKey), findsOneWidget);
    // Only the name: no key, no permission switch.
    expect(find.byKey(RoleEditorSheet.keyFieldKey), findsNothing);
    expect(
        find.byKey(RoleEditorSheet.permissionKeyFor(
            WorkspacePermission.manageMembers)),
        findsNothing);
    await tester.enterText(
        find.byKey(RoleEditorSheet.nameKeyFor('en')), 'Board member');
    await tester.pump();
    await tester.tap(find.byKey(RoleEditorSheet.saveKey));
    await tester.pumpAndSettle();
    expect(s.roles.roles.firstWhere((r) => r.builtin).names['en'],
        'Board member');
    expect(find.text('Board member'), findsOneWidget);

    await _pump(tester, const MemberPage(memberId: 'ben'),
        workspace: s.workspace, roles: s.roles);
    expect(
      find.descendant(
          of: find.byKey(MemberRolesCard.administratorKey),
          matching: find.text('Board member')),
      findsOneWidget,
    );
  });

  testWidgets("the space's own roles list the Administrator, whose holders "
      'are shown but given on the member page', (tester) async {
    final s = _seed();
    s.roles.assignments['role-a'] = ['ben'];
    await _pump(tester, const RolesOfSpaceScreen(),
        workspace: s.workspace, roles: s.roles);
    expect(find.text('Built in. What it may do is set in Roles.'),
        findsOneWidget);
    await tester.tap(find.byKey(RolesOfSpaceScreen.rowKeyFor('admin')));
    await tester.pumpAndSettle();
    expect(find.byKey(RoleHoldersSection.holderKeyFor('ben')), findsOneWidget);
    expect(find.byKey(RoleHoldersSection.addKey), findsNothing);
  });

  testWidgets('an invitation carries the roles chosen for the new member, '
      'and a delegate cannot send one holding more than they hold',
      (tester) async {
    final s = _seed(
      viewerOwner: false,
      // An Administrator (who invites) the owner let manage roles.
      rolePermissions: const {
        'admin': ['manageRoles', 'viewFinances', 'manageMembers'],
      },
    );
    s.workspace.myMember = _member('me', admin: true);
    s.roles.roles.add(const WorkspaceRole(
      id: 'role-l',
      key: 'lecteur',
      names: {'en': 'Reader'},
      permissions: {WorkspacePermission.viewFinances},
      sortOrder: 2,
    ));
    tester.view.physicalSize = const Size(800, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpApp(tester, Builder(
            builder: (context) => TextButton(
              onPressed: () => showInviteSheet(
                context,
                workspace: s.workspace.workspaces.first,
                role: InviteRole.user,
              ),
              child: const Text('open'),
            ),
          ), overrides: [
          ...standardTestOverrides(workspace: s.workspace, roles: s.roles),
          linkLauncherProvider.overrideWithValue((uri) async => true),
        ]);
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    final treasurer = tester.widget<FilterChip>(
        find.byKey(InviteRolesPicker.chipKeyFor('tresorier')));
    expect(treasurer.onSelected, isNull,
        reason: 'the treasurer issues invoices, the delegate does not');
    await tester.tap(find.byKey(InviteRolesPicker.chipKeyFor('lecteur')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('invite-whatsapp')));
    await tester.tap(find.byKey(const ValueKey('invite-whatsapp')));
    await tester.pumpAndSettle();

    final code = s.workspace.mintedInvitations.single.code;
    expect(s.roles.invitationRoles[code], ['lecteur']);

    // the next person starts without the role that was chosen for this one
    await tester.tap(find.byKey(const ValueKey('invite-another')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<FilterChip>(find.byKey(InviteRolesPicker.chipKeyFor('lecteur'))).selected,
      isFalse,
    );
    await tester.tap(find.byKey(const ValueKey('invite-whatsapp')));
    await tester.pumpAndSettle();
    final next = s.workspace.mintedInvitations.last.code;
    expect(next, isNot(code));
    expect(s.roles.invitationRoles[next] ?? const <String>[], isEmpty);
  });

  // #2137 — the member page offers "Add a service" to whoever holds
  // manageServices through a role, as record_service_charge now accepts.
  testWidgets('a role holding manageServices finds "Add a service" on '
      "another member's page; a plain member does not", (tester) async {
    final s = _seed(viewerOwner: false);
    s.roles.roles.add(const WorkspaceRole(
      id: 'role-c',
      key: 'catalogue',
      names: {'en': 'Catalogue'},
      permissions: {WorkspacePermission.manageServices},
    ));
    s.roles.assignments['role-c'] = ['me'];
    await _pump(tester, const MemberPage(memberId: 'ben'),
        workspace: s.workspace, roles: s.roles);
    expect(find.byKey(const ValueKey('member-page-action-service')),
        findsOneWidget);

    final plain = _seed(viewerOwner: false);
    await _pump(tester, const MemberPage(memberId: 'ben'),
        workspace: plain.workspace, roles: plain.roles);
    expect(find.byKey(const ValueKey('member-page-action-service')),
        findsNothing);
  });

  testWidgets('another role adds to the base role: both chips show, and the '
      'base role cannot be taken away', (tester) async {
    final s = _seed();
    await _pump(tester, const MemberPage(memberId: 'ben'),
        workspace: s.workspace, roles: s.roles);
    await _openAddSheet(tester);
    await tester.tap(find.byKey(const ValueKey('role-assign-tresorier')));
    await tester.pumpAndSettle();
    expect(find.byKey(MemberRolesCard.baseRoleKey), findsOneWidget);
    expect(find.byKey(MemberRolesCard.chipKeyFor('tresorier')), findsOneWidget);
    // The base role is a plain chip: nothing to delete, it is mandatory.
    expect(tester.widget(find.byKey(MemberRolesCard.baseRoleKey)), isA<ReadOnlyChip>());
  });
}
