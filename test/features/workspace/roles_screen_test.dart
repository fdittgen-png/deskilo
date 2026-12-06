// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #513 — CENTRALIZED role management: one permission catalog, one
// matrix per workspace. The owner always holds everything (locked
// row); whoever holds manageRoles edits the other rows; everyone else
// reads the matrix — their own role highlighted — but cannot change
// a thing.
import 'dart:io';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/refusal_matchers.dart';

Future<FakeWorkspaceRepository> _pumpRoles(
  WidgetTester tester, {
  FakeWorkspaceRepository? workspace,
}) async {
  tester.view.physicalSize = const Size(800, 2800);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  workspace ??= FakeWorkspaceRepository.withWorkspace();
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final context = tester.element(find.byType(Scaffold).first);
  GoRouter.of(context).go('/roles');
  await tester.pumpAndSettle();
  return workspace;
}

void main() {
  group('permission model (#513)', () {
    test('defaults match today: owner all, co-owner all, admin the '
        'admin set, member none', () {
      expect(defaultPermissionsFor(PermissionRole.owner),
          WorkspacePermission.values.toSet());
      expect(defaultPermissionsFor(PermissionRole.coOwner),
          WorkspacePermission.values.toSet());
      expect(
        defaultPermissionsFor(PermissionRole.admin),
        {
          WorkspacePermission.manageMembers,
          WorkspacePermission.manageDocuments,
          WorkspacePermission.manageServices,
          WorkspacePermission.approveExpenses,
          WorkspacePermission.viewFinances,
          WorkspacePermission.viewNegotiations,
          WorkspacePermission.manageNegotiations,
          // #881 — admins may request payment-condition changes.
          WorkspacePermission.paymentTermsEdit,
          // #982 — what admins always could, now as permissions.
          WorkspacePermission.manageSites,
          WorkspacePermission.manageReservations,
          WorkspacePermission.operateKiosk,
          WorkspacePermission.exportData,
          WorkspacePermission.viewPersonalData,
          WorkspacePermission.deployToDev,
          WorkspacePermission.accessProd,
          // #1921 — admins keep reading the capacity figures.
          WorkspacePermission.viewAnalytics,
          // #4448 — admins lay out the tills.
          WorkspacePermission.configureTill,
          // #4476 — admins change a price at the till.
          WorkspacePermission.overrideTillPrice,
          // #4575 — admins approve a discount above the limit at the till.
          WorkspacePermission.approveCounterDiscounts,
          // #3635 — admins read the rosters and check people in.
          WorkspacePermission.viewRoster,
          WorkspacePermission.checkInSessions,
        },
      );
      expect(defaultPermissionsFor(PermissionRole.member), isEmpty);
    });

    test('a stored matrix row REPLACES the defaults; the legacy '
        'adminInvoicing flag keeps granting invoicing to admins', () {
      final workspace = FakeWorkspaceRepository.withWorkspace()
          .workspaces
          .single
          .copyWith(rolePermissions: {
        'admin': ['issueInvoices'],
      });
      final granted =
          permissionsForRole(PermissionRole.admin, workspace);
      expect(granted, {WorkspacePermission.issueInvoices});

      final flagged = workspace.copyWith(
        rolePermissions: const {},
        featureFlags: const {'adminInvoicing': true},
      );
      expect(
        permissionsForRole(PermissionRole.admin, flagged),
        contains(WorkspacePermission.issueInvoices),
      );
    });

    test('#1333 — the adminInvoicing grant follows the requires chain, as '
        'has_permission_raw does since 0227: stored on under Invoicing '
        'switched off grants nothing', () {
      final workspace = FakeWorkspaceRepository.withWorkspace()
          .workspaces
          .single
          .copyWith(rolePermissions: const {}, featureFlags: const {
        'adminInvoicing': true,
        'invoicing': false,
      });
      expect(
        permissionsForRole(PermissionRole.admin, workspace),
        isNot(contains(WorkspacePermission.issueInvoices)),
      );
    });
  });

  testWidgets(
      'the OWNER edits the matrix: owner row locked all-on, toggling an '
      'admin permission persists through the repository (#513)',
      (tester) async {
    final workspace = await _pumpRoles(tester);

    // Owner row: everything checked and locked.
    final ownerTile = find.byKey(
        const ValueKey('perm-owner-manageRoles'));
    expect(ownerTile, findsOneWidget);
    expect(
        tester.widget<CheckboxListTile>(ownerTile).onChanged, isNull);
    expect(tester.widget<CheckboxListTile>(ownerTile).value, isTrue);

    // Grant the admins invoicing.
    final adminInvoicing =
        find.byKey(const ValueKey('perm-admin-issueInvoices'));
    await tester.scrollUntilVisible(adminInvoicing, 300,
        scrollable: find.byType(Scrollable).first);
    // #881 — one more permission row: the tile may sit at the viewport
    // edge after the scroll, where a tap on its centre misses.
    await tester.ensureVisible(adminInvoicing);
    await tester.pumpAndSettle();
    expect(tester.widget<CheckboxListTile>(adminInvoicing).value, isFalse);
    await tester.tap(adminInvoicing);
    await tester.pumpAndSettle();

    final stored =
        workspace.workspaces.single.rolePermissions['admin'] as List;
    expect(stored, contains('issueInvoices'));
    expect(
        tester.widget<CheckboxListTile>(adminInvoicing).value, isTrue);
  });

  testWidgets(
      'a plain ADMIN without manageRoles is not let into the matrix: a screen '
      'opens only for the permission it is configured for', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember = workspace.myMember
        .copyWith(isOwner: false, isAdmin: true);
    await _pumpRoles(tester, workspace: workspace);

    expect(find.textContaining('Read-only'), findsNothing);
    expect(find.byKey(const ValueKey('perm-admin-manageMembers')), findsNothing);
  });

  test('the fake repository refuses matrix edits without manageRoles, '
      'like set_role_permissions', () async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.myMember = workspace.myMember
        .copyWith(isOwner: false, isAdmin: true);
    await expectLater(
      workspace.setRolePermissions(
          workspace.workspaces.single.id, 'member', const []),
      throwsRefusal(DkCode.dkn01),
    );
    // An active CO-OWNER holds manageRoles by default ("can have
    // less" — until the owner takes it away).
    workspace.myMember =
        workspace.myMember.copyWith(coOwner: CoOwnerStatus.active);
    await workspace.setRolePermissions(
        workspace.workspaces.single.id, 'member', const ['viewFinances']);
    expect(
      workspace.workspaces.single.rolePermissions['member'],
      ['viewFinances'],
    );
  });

  test('migration 0104 wires the helper, the RPC and the permission '
      'gates', () {
    // #749 — the two agreement permissions arrive with 0139.
    final sql = File('supabase/migrations/0104_role_permissions.sql')
            .readAsStringSync() +
        File('supabase/migrations/0139_negotiation_permissions.sql')
            .readAsStringSync() +
        File('supabase/migrations/0144_money_validation_parity.sql')
            .readAsStringSync() +
        // #881 — paymentTermsEdit: has_permission defaults (0154) and
        // the set_role_permissions catalog (0155).
        File('supabase/migrations/0154_member_payment_terms.sql')
            .readAsStringSync() +
        File('supabase/migrations/0155_payment_terms_permission_catalog.sql')
            .readAsStringSync() +
        File('supabase/migrations/0180_permission_catalog_nine.sql')
            .readAsStringSync();
    expect(sql, contains('role_permissions jsonb'));
    expect(sql, contains('has_permission'));
    expect(sql, contains('set_role_permissions'));
    // The catalog mirrors the Dart enum, name for name — the LATEST
    // set_role_permissions catalog array itself (#816: the 0104 array
    // lacked the two negotiation permissions while the file text
    // mentioned them elsewhere, and the RPC refused the client's own
    // payload with "unknown permission").
    // #982 — the nine permissions arrive with 0180; #989 — the three
    // deploy permissions extend that array by anchor in 0185; 0195 moves
    // the array into role_permission_catalog(), and #1921 reads the
    // LATEST definition of that function.
    final definers = Directory('supabase/migrations')
        .listSync()
        .whereType<File>()
        .where((f) => f.readAsStringSync().contains(
            'create or replace function public.role_permission_catalog()'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));
    final latest = definers.last.readAsStringSync();
    final from = latest.indexOf(
        'create or replace function public.role_permission_catalog()');
    final catalog = RegExp(r"select array\[([^\]]+)\]")
        .firstMatch(latest.substring(from))!
        .group(1)!;
    for (final permission in WorkspacePermission.values) {
      expect(catalog, contains("'${permission.wireName}'"),
          reason: '${permission.wireName} must be in the SQL catalog');
    }
    // Both invoicing RPCs consult the central permission now.
    expect(
        'has_permission'.allMatches(sql).length, greaterThanOrEqualTo(4));
    expect(sql, contains("public.has_permission(v_invoice.workspace_id, 'issueInvoices')"));
    expect(sql, contains("public.has_permission(p_workspace_id, 'issueInvoices')"));
  });
}
