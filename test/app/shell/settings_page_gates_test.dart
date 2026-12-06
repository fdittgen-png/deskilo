// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4655 -- one gate per page, decided by what the server allows: for each person, the menu offers the legal identity,
// the stock settings, the VAT declarations and the payment instructions exactly when the router opens them. The legal
// identity is the owner's (the server's column guard on workspaces); the stock settings open for who manages the stock
// or the configuration, and for who changes the stock rules; the declarations for the owner and who reads the
// finances; the payment instructions for who manages the integrations.
import 'package:deskilo/app/shell/shell_drawer_entries.dart';
import 'package:deskilo/app/shell/shell_stock_entries.dart';
import 'package:deskilo/core/demo/data/auth_repository.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/router_paths.dart';

typedef _Person = ({
  String name,
  bool owner,
  bool admin,
  List<WorkspacePermission> extra,
});

/// A member of the one seeded business, holding the everyday rights and [extra] through the member row.
FakeWorkspaceRepository _as(_Person person) {
  final repo = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: true},
  );
  final ws = repo.workspaces.single;
  final matrix = everydayMatrix();
  repo.workspaces[0] = ws.copyWith(
    rolePermissions: {
      ...matrix,
      'member': [
        ...matrix['member'] as List,
        for (final p in person.extra) p.wireName,
      ],
    },
  );
  repo.myMember = repo.myMember.copyWith(
    isAdmin: person.admin,
    isOwner: person.owner,
  );
  return repo;
}

const _people = <_Person>[
  (name: 'owner', owner: true, admin: true, extra: []),
  (name: 'admin', owner: false, admin: true, extra: []),
  (name: 'member', owner: false, admin: false, extra: []),
  (
    name: 'settings delegate',
    owner: false,
    admin: false,
    extra: [WorkspacePermission.workspaceSettings],
  ),
  (
    name: 'stock keeper',
    owner: false,
    admin: false,
    extra: [WorkspacePermission.manageStock],
  ),
  (
    name: 'configurator',
    owner: false,
    admin: false,
    extra: [WorkspacePermission.manageConfiguration],
  ),
  (
    name: 'finance reader',
    owner: false,
    admin: false,
    extra: [WorkspacePermission.viewFinances],
  ),
  (
    name: 'biller',
    owner: false,
    admin: false,
    extra: [WorkspacePermission.manageBilling],
  ),
  (
    name: 'integrator',
    owner: false,
    admin: false,
    extra: [WorkspacePermission.manageIntegrations],
  ),
];

const _pages = {
  '/legal-identity': 'drawer-legal-identity',
  '/stock/settings': 'drawer-stock-settings',
  '/vat-declarations': 'drawer-vat-declarations',
  '/payment-methods': 'drawer-payment-methods',
};

void main() {
  for (final person in _people) {
    testWidgets(
      '${person.name}: the menu offers each settings page exactly when it opens',
      (tester) async {
        final app = await bootRouter(
          tester,
          auth: FakeAuthRepository.signedIn(),
          workspace: _as(person),
        );
        final container = ProviderScope.containerOf(app.context);
        final entries = DrawerEntries(
          context: app.context,
          features: WorkspaceFeature.values.toSet(),
          permissions: container.read(myPermissionsProvider),
          accountMenu: false,
          permanent: false,
          visibleBranches: const [],
          tabTitles: const [],
          currentIndex: 0,
          onBranch: (_) {},
          go: (_, {push = false}) {},
          actsAsOwner:
              container.read(myMemberProvider).value?.actsAsOwner ?? false,
        );
        final offered = {
          for (final e in [
            ...entries.accounting(),
            ...entries.stockPages(),
            ...entries.administration(),
          ])
            e.key,
        };
        for (final MapEntry(key: page, value: entry) in _pages.entries) {
          final opens = await resolveRoute(app, page) == page;
          expect(
            offered.contains(entry),
            opens,
            reason: '${person.name} on $page: the menu and the route agree',
          );
        }
        if (person.name == 'settings delegate') {
          expect(
            await resolveRoute(app, '/legal-identity'),
            isNot('/legal-identity'),
            reason: 'the owner\'s page',
          );
          expect(
            await resolveRoute(app, '/stock/settings'),
            '/stock/settings',
            reason: 'the stock rules are theirs',
          );
        }
        if (person.name == 'finance reader') {
          expect(
            await resolveRoute(app, '/vat-declarations'),
            '/vat-declarations',
            reason: 'the server lets them read the declarations',
          );
        }
        if (person.name == 'integrator') {
          expect(
            await resolveRoute(app, '/payment-methods'),
            '/payment-methods',
            reason: 'the server lets them write the payment instructions',
          );
        }
        if (person.name == 'owner') {
          expect(offered, containsAll(_pages.values));
        }
      },
    );
  }
}
