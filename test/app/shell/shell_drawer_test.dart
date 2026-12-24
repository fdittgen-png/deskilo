// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The web shell: a hamburger drawer carries every destination and the
// bottom bar with its raised Reserve button is gone — web only.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_bottom_bar.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/core/demo/data/workspace_roles_repository.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_role.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';

Future<void> _pump(
  WidgetTester tester, {
  required bool web,
  FakeWorkspaceRepository? workspace,
  FakeWorkspaceRoles? roles,
  Size size = const Size(800, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace, roles: roles),
        webShellProvider.overrideWithValue(web),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

/// The drawer's list builds lazily: bring [key] into view from wherever
/// the list currently sits — scrolling down first, then back up.
Future<void> _reveal(WidgetTester tester, String key) async {
  final scrollable = find.descendant(
      of: find.byKey(const ValueKey('shell-drawer')),
      matching: find.byType(Scrollable));
  final group = switch (key) {
    'drawer-members' || 'drawer-roles' || 'drawer-nfc-config' => 'people',
    // #3071 — what is sold and what is collected share one group.
    'drawer-invoices' || 'drawer-invoice-register' || 'drawer-services' ||
    'drawer-guest-passes' || 'drawer-accessories' ||
    'drawer-billing' || 'drawer-payment-methods' || 'drawer-payment-config' => 'sales',
    'drawer-cash' || 'drawer-accounting' || 'drawer-legal-identity' => 'finance',
    // #2313 — every report and the BI in their own group.
    'drawer-bi' || 'drawer-reports-finance' || 'drawer-reports-documents' || 'drawer-reports-templates' => 'reporting',
    'drawer-setup-guide' || 'drawer-master-data' || 'drawer-availability' => 'workspace',
    _ => null,
  };
  if (group != null && find.byKey(ValueKey(key)).evaluate().isEmpty) {
    // The group opens on its daily pages; an entry that is read or
    // configured waits under its own fold. The drawer has slid in
    // before its heading is tapped.
    await tester.pumpAndSettle();
    await openMenuGroup(tester, group);
    if (find.byKey(ValueKey(key)).evaluate().isEmpty) {
      await openMenuGroupWhole(tester, group);
    }
    await tester.pumpAndSettle();
  }
  try {
    await tester.scrollUntilVisible(find.byKey(ValueKey(key)), 80,
        scrollable: scrollable);
  } on StateError {
    await tester.scrollUntilVisible(find.byKey(ValueKey(key)), -80,
        scrollable: scrollable);
  }
  await tester.pumpAndSettle();
}

void main() {
  for (final invoicing in [true, false]) {
  testWidgets('Reporting opens the permitted financial reports for an admin; invoicing=$invoicing', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'invoicing': invoicing, 'workspaceStatus': true});
    workspace.myMember = workspace.myMember.copyWith(isOwner: false, isAdmin: true);
    await _pump(tester, web: true, workspace: workspace);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    if (!invoicing) {
      expect(find.byKey(const ValueKey('drawer-reports-finance')), findsNothing);
      expect(find.byKey(const ValueKey('drawer-invoices')), findsNothing);
      return;
    }
    await _reveal(tester, 'drawer-reports-finance');
    await tester.tap(find.byKey(const ValueKey('drawer-reports-finance')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('workspace-section-documents')), findsNothing);
    expect(find.byKey(const Key('workspaceSettingsExportPdf')), findsNothing);
    expect(find.byKey(const ValueKey('reports-status')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reports-register')));
    await tester.pumpAndSettle();
    expect(find.text('Invoice register'), findsOneWidget);
  });
  }

  testWidgets('#2313 — Reporting holds every report section, and each '
      'sub-item opens its own tab', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
        featureFlags: const {'invoicing': true, 'workspaceStatus': true});
    await _pump(tester, web: true, workspace: workspace);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    // Not under Sales & collections any more.
    await _reveal(tester, 'drawer-invoices');
    expect(find.byKey(const ValueKey('drawer-reports-finance')), findsNothing);

    await _reveal(tester, 'drawer-reports-documents');
    await tester.tap(find.byKey(const ValueKey('drawer-reports-documents')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('workspaceSettingsExportPdf')), findsOneWidget,
        reason: 'the documents tab opens, not the first one');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await _reveal(tester, 'drawer-reports-finance');
    await tester.tap(find.byKey(const ValueKey('drawer-reports-finance')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('reports-register')), findsOneWidget);
  });

  testWidgets('on the web the bar is gone and the drawer carries every '
      'destination', (tester) async {
    await _pump(tester, web: true);
    expect(find.byType(ShellBottomBar), findsNothing);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shell-drawer')), findsOneWidget);
    for (final key in [
      'drawer-reserve', 'drawer-tab-1', 'drawer-tab-2',
      'drawer-tab-3', 'drawer-setup-guide',
      'drawer-members', 'drawer-roles', 'drawer-invoices', 'drawer-billing',
      'drawer-settings', 'drawer-privacy',
    ]) {
      await _reveal(tester, key);
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }
    // The calendar holds the alerts and events: the drawer has no Events entry.
    expect(find.byKey(const ValueKey('drawer-events')), findsNothing);
    await _reveal(tester, 'drawer-tab-1');
    await tester.tap(find.byKey(const ValueKey('drawer-tab-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shell-drawer')), findsNothing);
    expect(find.widgetWithText(AppBar, 'Calendar'), findsOneWidget);

    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    await _reveal(tester, 'drawer-members');
    await tester.tap(find.byKey(const ValueKey('drawer-members')));
    await tester.pumpAndSettle();
    expect(find.text('Members & plans'), findsWidgets);
  });

  testWidgets('administration groups disclose destinations deliberately', (tester) async {
    await _pump(tester, web: true);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('People & access'), findsOneWidget);
    expect(find.text('Sales & collections'), findsOneWidget);
    expect(find.text('Cash & accounting'), findsOneWidget);
    expect(find.text('Workspace setup'), findsOneWidget);
    expect(find.byKey(const ValueKey('drawer-members')), findsNothing);
    await tester.tap(find.text('People & access'));
    await tester.pumpAndSettle();
    await _reveal(tester, 'drawer-members');
    await tester.tap(find.byKey(const ValueKey('drawer-members')));
    await tester.pumpAndSettle();
    expect(find.text('Members & plans'), findsWidgets);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('drawer-members')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Accounting & VAT is an entry of Cash & accounting, there with '
      'its daily pages, that opens the accounting page; the legal identity '
      'waits under Setup', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
        featureFlags: const {'moneyTab': true, 'invoicing': true});
    await _pump(tester, web: true, workspace: workspace);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Accounting & VAT'), findsNothing,
        reason: 'closed with its group');
    await tester.pumpAndSettle();
    await openMenuGroup(tester, 'finance');
    expect(menuPlaceOf(tester, 'drawer-cash'), 'finance');
    expect(menuPlaceOf(tester, 'drawer-accounting'), 'finance');
    expect(find.byKey(const ValueKey('drawer-legal-identity')), findsNothing,
        reason: 'closed until Setup is opened');
    await openMenuGroup(tester, 'finance-setup');
    expect(menuPlaceOf(tester, 'drawer-legal-identity'), 'finance-setup');
    await _reveal(tester, 'drawer-accounting');
    await tester.tap(find.byKey(const ValueKey('drawer-accounting')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('accounting-hub')), findsOneWidget);
  });

  testWidgets('a member with no finance right sees neither Sales & collections nor '
      'Cash & accounting, header included', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(
      featureFlags: const {'customRoles': true, 'moneyTab': true, 'invoicing': true},
    )..myMember = const Member(
        id: 'member-1',
        workspaceId: 'ws-1',
        userId: 'user-1',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
      );
    final roles = FakeWorkspaceRoles()
      ..callerMemberId = 'member-1'
      ..roles.add(const WorkspaceRole(
        id: 'role-m',
        key: 'members',
        names: {'en': 'Members'},
        permissions: {WorkspacePermission.manageMembers},
      ))
      ..assignments['role-m'] = ['member-1'];
    await _pump(tester, web: true, workspace: workspace, roles: roles);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('People & access'), findsOneWidget);
    expect(find.text('Sales & collections'), findsNothing);
    expect(find.text('Cash & accounting'), findsNothing);
    expect(find.text('Accounting & VAT'), findsNothing);
  });

  for (final (who, rights, offered) in const [
    ('who designs documents', {WorkspacePermission.designDocuments}, true),
    ('who keeps the links of the document library', {WorkspacePermission.manageDocuments}, false),
    ('who does both', {WorkspacePermission.designDocuments, WorkspacePermission.manageDocuments}, true),
    ('who does neither', {WorkspacePermission.useMessages}, false),
  ]) {
    testWidgets('$who: the menu offers the report templates only with the '
        'right to save them', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace(
        featureFlags: const {'customRoles': true, 'invoicePdfTemplate': true, 'reportDesigner': true},
      )..myMember = const Member(
          id: 'member-1',
          workspaceId: 'ws-1',
          userId: 'user-1',
          isAdmin: false,
          isOwner: false,
          status: MemberStatus.active,
        );
      final roles = FakeWorkspaceRoles()
        ..callerMemberId = 'member-1'
        ..roles.add(WorkspaceRole(
          id: 'role-d',
          key: 'designs',
          names: const {'en': 'Designs'},
          permissions: rights,
        ))
        ..assignments['role-d'] = ['member-1'];
      await _pump(tester, web: true, workspace: workspace, roles: roles);
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pump(const Duration(seconds: 1));
      // A group without an entry draws nothing, its heading included.
      expect(find.descendant(of: menuGroup('reporting'), matching: find.byType(Text)),
          offered ? findsWidgets : findsNothing);
      if (!offered) return;
      await _reveal(tester, 'drawer-reports-templates');
      await tester.tap(find.byKey(const ValueKey('drawer-reports-templates')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byKey(const ValueKey('reports-templates')), findsOneWidget);
    });
  }

  testWidgets('native keeps the bar and has no drawer', (tester) async {
    await _pump(tester, web: false);
    expect(find.byType(ShellBottomBar), findsOneWidget);
    expect(find.byTooltip('Open navigation menu'), findsNothing);
  });

  testWidgets('task groups and their destinations fit enlarged phone text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _pump(tester, web: true, size: const Size(320, 1100));
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    for (final key in ['drawer-members', 'drawer-invoices', 'drawer-setup-guide']) {
      await _reveal(tester, key);
      expect(find.byKey(ValueKey(key)), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
    await tester.tap(find.byKey(const ValueKey('drawer-setup-guide')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shell-drawer')), findsNothing,
        reason: 'the Configure workspace door opened its page');
    expect(tester.takeException(), isNull);
  });

  // #4485 — the Master data page is a door of the Workspace setup group.
  testWidgets('the Workspace setup group opens the Master data page', (tester) async {
    await _pump(tester, web: true);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pump(const Duration(seconds: 1));
    await _reveal(tester, 'drawer-master-data');
    await tester.tap(find.byKey(const ValueKey('drawer-master-data')));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const ValueKey('master-data-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('master-data-card-units')), findsOneWidget);
  });

  // #2137 — every administration entry asks the permission its route
  // asks, so a member given it through one of the space's own roles finds
  // the way there, and a member without it does not.
  testWidgets('a member holding permissions through a role finds their '
      'entries; a plain member finds none', (tester) async {
    FakeWorkspaceRepository workspaceAs() =>
        FakeWorkspaceRepository.withWorkspace(
          featureFlags: const {'customRoles': true},
        )..myMember = const Member(
            id: 'member-1',
            workspaceId: 'ws-1',
            userId: 'user-1',
            isAdmin: false,
            isOwner: false,
            status: MemberStatus.active,
          );
    const entries = [
      'drawer-setup-guide', 'drawer-members', 'drawer-availability',
      'drawer-services', 'drawer-billing', 'drawer-payment-methods',
    ];
    final roles = FakeWorkspaceRoles()
      ..callerMemberId = 'member-1'
      ..roles.add(const WorkspaceRole(
        id: 'role-o',
        key: 'office',
        names: {'en': 'Office'},
        permissions: {
          WorkspacePermission.workspaceSettings,
          WorkspacePermission.manageMembers,
          WorkspacePermission.manageServices,
          WorkspacePermission.manageBilling,
          WorkspacePermission.manageIntegrations,
        },
      ))
      ..assignments['role-o'] = ['member-1'];
    await _pump(tester, web: true, workspace: workspaceAs(), roles: roles);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    for (final key in entries) {
      await _reveal(tester, key);
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
    }

    await _pump(tester, web: true, workspace: workspaceAs(),
        roles: FakeWorkspaceRoles());
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    for (final key in entries) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
  });
}
