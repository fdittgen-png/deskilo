// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup step of the employees: the way to the roles first, the way to the employees for whoever holds a right over
// pay, and what is said to everybody else.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/setup_steps.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_employees_step.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Shows the step to somebody who holds [held], with the two pages it leads to.
Future<GoRouter> _pump(WidgetTester t, Set<WorkspacePermission> held, {double width = 1024}) async {
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: SetupEmployeesStep())),
      for (final path in ['/roles', Routes.membersEmployees])
        GoRoute(path: path, builder: (_, _) => Scaffold(key: ValueKey('at-$path'))),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    t,
    Router.withConfig(config: router),
    size: Size(width, 900),
    overrides: [...standardTestOverrides(), myPermissionsProvider.overrideWithValue(held)],
  );
  await t.pump(const Duration(milliseconds: 300));
  return router;
}

/// Taps [key] and lets the next page come in.
Future<void> _open(WidgetTester t, String key) async {
  await t.tap(_key(key));
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

void main() {
  for (final width in [390.0, 1024.0, 1440.0]) {
    testWidgets('an owner without a right over pay is sent to the roles first, at $width', (t) async {
      await _pump(t, {WorkspacePermission.manageRoles}, width: width);
      expect(_key('setup-employees-open'), findsNothing);
      expect(_key('setup-employees-no-right'), findsOneWidget);
      await _open(t, 'setup-employees-roles');
      expect(_key('at-/roles'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('whoever holds one of the rights opens the employees', (t) async {
    for (final right in [WorkspacePermission.viewPay, WorkspacePermission.managePay]) {
      await _pump(t, {right});
      expect(_key('setup-employees-no-right'), findsNothing);
      expect(_key('setup-employees-roles'), findsNothing);
      await _open(t, 'setup-employees-open');
      expect(_key('at-${Routes.membersEmployees}'), findsOneWidget);
      await t.pumpWidget(const SizedBox.shrink());
    }
  });

  test('the step stands in the guide while employees is on, and holds nothing back', () {
    final step = setupSteps.singleWhere((s) => s.id == 'employees');
    expect(step.feature, WorkspaceFeature.employees);
    expect(step.required, isFalse);
    expect(step.evidence, 'manual');
  });
}
