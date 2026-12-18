// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3926 — at the desk, the cash page's doors are entries of the menu: Cash &
// accounting holds money in and out and the bank statements among its daily
// pages, directly in the group (#4836), each shown only with its own right and flag, neither when neither
// shows. The cash page goes to the first door the person may open (in and
// out, else the purchases, else the money page). On a phone the menu keeps
// its Cash entry and the page stays.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_statements_sheet.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/menu_groups.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _cashFeatures = {
  WorkspaceFeature.moneyTab,
  WorkspaceFeature.workspaceStatus,
  WorkspaceFeature.bankImport,
  WorkspaceFeature.purchases,
};

class _Person implements AccessContext {
  _Person(this.permissions, {this.features = _cashFeatures});

  final Set<WorkspaceFeature> features;
  @override
  final Set<WorkspacePermission> permissions;
  @override
  bool get actsAsOwner => false;
  @override
  bool get canAdminister => false;
  @override
  bool get hasPairedTwin => false;
  @override
  bool get isAdmin => false;
  @override
  Set<WorkspaceFeature> get enabledFeatures => features;
  @override
  bool featureEnabled(WorkspaceFeature feature) => features.contains(feature);
  @override
  String get startPage => '/reserve';
}

Future<void> _pumpMenu(
  WidgetTester tester, {
  required bool permanent,
  required Set<WorkspacePermission> permissions,
  Set<WorkspaceFeature> features = _cashFeatures,
  Size size = const Size(1440, 2400),
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace();
  workspace.myMember = workspace.myMember.copyWith(
    isOwner: false,
    isAdmin: true,
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => Scaffold(
          body: SizedBox(
            width: 320,
            child: ShellDrawer(
              permanent: permanent,
              tabTitles: const [],
              visibleBranches: const [],
              currentIndex: 0,
              onBranch: (_) {},
              pendingEvents: 0,
            ),
          ),
        ),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      enabledFeaturesSyncProvider.overrideWithValue(features),
      myPermissionsProvider.overrideWithValue(permissions),
    ],
  );
  await tester.pumpAndSettle();
}

Future<GoRouter> _pumpApp(
  WidgetTester tester, {
  required Size size,
  required Set<WorkspacePermission> permissions,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {for (final f in _cashFeatures) f.name: true},
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(_cashFeatures),
        myPermissionsProvider.overrideWithValue(permissions),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider);
}

void main() {
  group('the cash page at the desk goes to the first door the person may '
      'open', () {
    test('money in and out, for who reads the finances', () {
      expect(
        cashDeskLanding(_Person({WorkspacePermission.viewFinances})),
        '/money/status',
      );
    });
    test('the purchases, for who manages them only', () {
      expect(
        cashDeskLanding(_Person({WorkspacePermission.managePurchases})),
        '/money/purchases',
      );
    });
    test('the money page, for who may open neither', () {
      expect(
        cashDeskLanding(_Person({WorkspacePermission.manageBilling})),
        '/money',
      );
      expect(
        cashDeskLanding(
          _Person(
            {WorkspacePermission.viewFinances},
            features: {WorkspaceFeature.moneyTab},
          ),
        ),
        '/money',
        reason: 'a door whose feature is off is not one to open',
      );
    });
  });

  for (final role in [
    (
      name: 'a finance reader',
      rights: {WorkspacePermission.viewFinances},
      entries: {'drawer-cash-in-out', 'drawer-bank-statements'},
    ),
    (
      name: 'an invoicer',
      rights: {WorkspacePermission.issueInvoices},
      entries: {'drawer-bank-statements'},
    ),
    (
      name: 'a buyer',
      rights: {WorkspacePermission.managePurchases},
      entries: <String>{},
    ),
  ]) {
    testWidgets('at the desk ${role.name} finds exactly the cash doors their '
        'rights open', (tester) async {
      await _pumpMenu(tester, permanent: true, permissions: role.rights);
      if (menuGroupShown('finance')) {
        await openMenuGroupWhole(tester, 'finance');
      } else {
        expect(role.entries, isEmpty);
      }
      for (final key in const [
        'drawer-cash-in-out',
        'drawer-bank-statements',
      ]) {
        expect(
          find.byKey(ValueKey(key)),
          role.entries.contains(key) ? findsOneWidget : findsNothing,
          reason: key,
        );
      }
      // With these features the group shows one level only: no heading.
      expect(menuLevelsOf(tester, 'finance'), isEmpty);
      for (final key in role.entries) {
        expect(menuPlaceOf(tester, key), 'finance', reason: key);
      }
      expect(find.byKey(const ValueKey('drawer-cash')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('where the group also holds a report and a setting, the cash '
      'doors are its daily pages, there as soon as the group opens', (
    tester,
  ) async {
    await _pumpMenu(
      tester,
      permanent: true,
      permissions: {
        WorkspacePermission.viewFinances,
        WorkspacePermission.manageBilling,
      },
      features: {
        ..._cashFeatures,
        WorkspaceFeature.invoicing,
        WorkspaceFeature.vatManagement,
      },
    );
    await openMenuGroup(tester, 'finance');
    expect(menuLevelsOf(tester, 'finance'), [
      'finance-reports',
      'finance-setup',
    ]);
    for (final key in ['drawer-cash-in-out', 'drawer-bank-statements']) {
      expect(menuPlaceOf(tester, key), 'finance', reason: key);
    }
    expect(find.byKey(const ValueKey('drawer-cash')), findsNothing);
  });

  testWidgets('on a phone the menu keeps its Cash entry and none of the '
      'desk\'s cash doors', (tester) async {
    await _pumpMenu(
      tester,
      permanent: false,
      permissions: {WorkspacePermission.viewFinances},
    );
    await openMenuGroupWhole(tester, 'finance');
    expect(find.byKey(const ValueKey('drawer-cash')), findsOneWidget);
    for (final key in ['drawer-cash-in-out', 'drawer-bank-statements']) {
      expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
    }
  });

  // The statements open as a sheet over the desk: at 1024 as at 1440 it
  // lies within the window and nothing in it overflows.
  // #5136 -- the statements are a page of their own: the entry goes to its address.
  for (final size in const [Size(1024, 768), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} the bank entry goes to the '
        'statements\' page, whole', (tester) async {
      final desk = await _pumpApp(
        tester,
        size: size,
        permissions: {WorkspacePermission.viewFinances},
      );
      if (size.width >= 1440) {
        await openMenuGroupWhole(tester, 'finance');
        await tester.tap(find.byKey(const ValueKey('drawer-bank-statements')));
      } else {
        // The narrower window folds the menu: the address is asked directly.
        desk.go('/money/bank');
      }
      await tester.pumpAndSettle();
      expect(desk.routeInformationProvider.value.uri.path, '/money/bank');
      final page = find.byType(BankStatementsView);
      expect(page, findsOneWidget);
      final rect = tester.getRect(page);
      expect(
        (Offset.zero & size).intersect(rect),
        rect,
        reason: 'the statements lie within the window',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('at 1440 the cash page goes to money in and out; a phone '
      'keeps it', (tester) async {
    final desk = await _pumpApp(
      tester,
      size: const Size(1440, 900),
      permissions: {WorkspacePermission.viewFinances},
    );
    desk.go('/money/cash');
    await tester.pumpAndSettle();
    expect(desk.routeInformationProvider.value.uri.path, '/money/status');
  });

  testWidgets('on a phone the cash page stays', (tester) async {
    final phone = await _pumpApp(
      tester,
      size: const Size(390, 844),
      permissions: {WorkspacePermission.viewFinances},
    );
    phone.go('/money/cash');
    await tester.pumpAndSettle();
    expect(phone.routeInformationProvider.value.uri.path, '/money/cash');
  });
}
