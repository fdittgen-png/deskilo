// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rights the app shows a person are the rights the server grants them,
// for every combination of owner, co-owner, administrator and member, with
// stored rights and with the usual ones. The server's rule is written down
// here once more, clause by clause as its two functions have it, and the
// app's answer is compared with it.
import 'dart:io';

import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';

/// A member with these three marks.
Member _member({
  required bool owner,
  required CoOwnerStatus coOwner,
  required bool admin,
  MemberStatus status = MemberStatus.active,
}) => Member(
  id: 'm',
  workspaceId: 'ws-1',
  userId: 'u',
  isAdmin: admin,
  isOwner: owner,
  coOwner: coOwner,
  status: status,
);

/// A business that stored [rights] per role and switched [flags].
Workspace _business({
  Map<String, dynamic> rights = const {},
  Map<String, dynamic> flags = const {},
}) => Workspace(
  id: 'ws-1',
  name: 'Test Space',
  countryCode: 'DE',
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'GOODCODE22',
  featureFlags: flags,
  rolePermissions: rights,
);

/// What `has_permission` answers for [right]: the member's own roles, then
/// the matrix, then development for whoever deploys to production.
bool _server(
  Member m,
  WorkspacePermission right, {
  required Map<String, dynamic> stored,
  required bool adminInvoicing,
  required Set<WorkspacePermission> custom,
}) {
  bool row(PermissionRole role, WorkspacePermission p) =>
      switch (stored[role.wireName]) {
        final List<dynamic> names => names.contains(p.wireName),
        _ => defaultPermissionsFor(role).contains(p),
      };
  bool raw(WorkspacePermission p) =>
      custom.contains(p) ||
      m.isOwner ||
      (m.coOwner == CoOwnerStatus.active && row(PermissionRole.coOwner, p)) ||
      (m.isAdmin &&
          (row(PermissionRole.admin, p) ||
              (p == WorkspacePermission.issueInvoices && adminInvoicing))) ||
      (!m.isAdmin &&
          !m.isOwner &&
          m.coOwner != CoOwnerStatus.active &&
          stored.containsKey('member') &&
          row(PermissionRole.member, p));
  return raw(right) ||
      (right == WorkspacePermission.deployToDev &&
          raw(WorkspacePermission.deployToProd));
}

void main() {
  const matrices = <String, Map<String, dynamic>>{
    'the usual rights': {},
    'a co-owner with less than an administrator': {
      'co_owner': ['manageRoles', 'viewCalendar'],
    },
    'a co-owner with nothing': {'co_owner': <String>[]},
    'every row stored': {
      'co_owner': ['manageBilling'],
      'admin': ['manageMembers', 'deployToProd'],
      'member': ['viewCalendar', 'makeReservations'],
    },
    'the member row alone': {
      'member': ['viewCalendar'],
    },
  };
  const customs = <String, Set<WorkspacePermission>>{
    'no role of the business': {},
    'a role of the business': {
      WorkspacePermission.deployToProd,
      WorkspacePermission.exportData,
    },
  };

  for (final MapEntry(key: matrix, value: stored) in matrices.entries) {
    group(matrix, () {
      for (final owner in [false, true]) {
        for (final coOwner in CoOwnerStatus.values) {
          for (final admin in [false, true]) {
            final who = [
              if (owner) 'owner',
              if (coOwner != CoOwnerStatus.none) '${coOwner.name} co-owner',
              if (admin) 'administrator',
              if (!owner && coOwner == CoOwnerStatus.none && !admin) 'member',
            ].join(' and ');
            test('$who has what the server grants', () {
              final member = _member(owner: owner, coOwner: coOwner, admin: admin);
              for (final invoicing in [false, true]) {
                final business = _business(
                  rights: stored,
                  flags: {
                    'customRoles': true,
                    'invoicing': true,
                    'adminInvoicing': invoicing,
                  },
                );
                for (final MapEntry(key: roles, value: custom) in customs.entries) {
                  expect(
                    effectivePermissions(member, business, custom: custom),
                    {
                      for (final p in WorkspacePermission.values)
                        if (_server(member, p,
                            stored: stored,
                            adminInvoicing: invoicing,
                            custom: custom))
                          p,
                    },
                    reason: '$roles, adminInvoicing $invoicing',
                  );
                }
              }
            });
          }
        }
      }
    });
  }

  test('a co-owner cut down to nothing keeps the rights of the administrator '
      'they also are', () {
    final both = _member(owner: false, coOwner: CoOwnerStatus.active, admin: true);
    final business = _business(rights: const {'co_owner': <String>[]});
    expect(effectivePermissions(both, business),
        defaultPermissionsFor(PermissionRole.admin));
    expect(permissionRoleOf(both), PermissionRole.coOwner,
        reason: 'the name on the screen stays the highest role');
  });

  test('nobody who is not active has a right', () {
    for (final status in MemberStatus.values) {
      if (status == MemberStatus.active) continue;
      expect(
        effectivePermissions(
          _member(
            owner: true,
            coOwner: CoOwnerStatus.active,
            admin: true,
            status: status,
          ),
          _business(),
        ),
        isEmpty,
      );
    }
  });

  test('the server still asks what is written down here', () {
    // A changed clause in either function has to be brought over by hand.
    for (final name in ['has_permission_raw', 'member_permission_raw']) {
      final sql = File('supabase/schema/functions/$name.sql')
          .readAsStringSync()
          .replaceAll(RegExp(r'\s+'), ' ');
      for (final clause in [
        "m.status = 'active' and ( m.is_owner or (m.co_owner = 'active' and (case when w.role_permissions ? 'co_owner'",
        "or (m.is_admin and ( (case when w.role_permissions ? 'admin'",
        "or (perm = 'issueInvoices' and public.feature_effective_in(w.feature_flags, 'adminInvoicing'))))",
        "or (not m.is_admin and not m.is_owner and m.co_owner <> 'active' and w.role_permissions ? 'member' and w.role_permissions->'member' ? perm)",
      ]) {
        expect(sql, contains(clause), reason: name);
      }
    }
  });
}
