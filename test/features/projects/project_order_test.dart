// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way from a project to a new purchase order for it, and back: who is offered it, on which project and which server,
// and that the project is read again after it.
import 'package:deskilo/features/money/presentation/widgets/purchase_order_project.dart' show purchaseOrderProjectSince;
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_schema_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'projects_fixture.dart';

const _sizes = {'phone': Size(390, 2600), 'desk': Size(1440, 2600)};
const _allOn = {
  WorkspaceFeature.standaloneInvoicing,
  WorkspaceFeature.serviceCategories,
  WorkspaceFeature.purchases,
  WorkspaceFeature.purchaseOrders,
};
const _buyer = {WorkspacePermission.issueInvoices, WorkspacePermission.managePurchases};
final _order = find.byKey(const ValueKey('project-order'));

/// Opens the project p-1, closed or open, on a server of [schema].
Future<FakeProjectDoor> _open(
  WidgetTester tester, {
  String size = 'phone',
  bool closed = false,
  List<ProjectRow> team = const [],
  int? schema = purchaseOrderProjectSince,
  Set<WorkspaceFeature> features = _allOn,
  Set<WorkspacePermission> permissions = _buyer,
}) async {
  final door = FakeProjectDoor(projects: [
    <String, Object?>{...project(), 'closed_on': closed ? '2026-12-01' : null},
  ], entries: team)
    ..answers['documents'] = <String, Object?>{'documents': const <ProjectRow>[]};
  await pumpProjects(
    tester,
    door,
    at: '/money/projects/p-1',
    size: _sizes[size]!,
    features: features,
    permissions: permissions,
    more: [currentWorkspaceSchemaProvider.overrideWithValue(schema)],
  );
  expect(find.byKey(const ValueKey('project-edit')), findsOneWidget, reason: 'the project is shown');
  return door;
}

void main() {
  for (final size in _sizes.keys) {
    testWidgets('on a $size, a new order opens for the project, and the project is read again on the way back', (tester) async {
      final door = await _open(tester, size: size);
      expect(find.descendant(of: _order, matching: find.text(en.stockEmptyOrder)), findsOneWidget);
      await tester.tap(_order);
      await tester.pumpAndSettle();
      expect(find.text('order-project=p-1'), findsOneWidget);
      int reads() => door.callsOf('documents').length + door.callsOf('overview').length;
      final before = reads();
      GoRouter.of(tester.element(find.text('order-project=p-1'))).pop(true);
      await tester.pumpAndSettle();
      expect(_order, findsOneWidget);
      expect(reads(), before + 2);
      expect(tester.takeException(), isNull);
    });
  }

  for (final (what, closed, said) in [
    ('names the project too', false, 'order-supplier=s-1&project=p-1'),
    ('of a closed project names the supplier alone', true, 'order-supplier=s-1'),
  ]) {
    testWidgets("an order from a supplier's card $what", (tester) async {
      await _open(tester, closed: closed, team: [entry('s-a', 'Partner', label: 'Print', supplier: 's-1')]);
      await tester.tap(find.text(en.projectsTabTeam));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('project-entry-order-s-a')));
      await tester.pumpAndSettle();
      expect(find.text(said), findsOneWidget);
    });
  }

  testWidgets('a closed project offers no order', (tester) async {
    await _open(tester, closed: true);
    expect(_order, findsNothing);
  });

  testWidgets('who manages no purchases is offered no order', (tester) async {
    await _open(tester, permissions: const {WorkspacePermission.issueInvoices});
    expect(_order, findsNothing);
  });

  testWidgets('without the function there is no order', (tester) async {
    await _open(tester, features: {..._allOn}..remove(WorkspaceFeature.purchaseOrders));
    expect(_order, findsNothing);
  });

  for (final schema in [purchaseOrderProjectSince - 1, null]) {
    testWidgets('a server of schema $schema is offered no order for a project', (tester) async {
      await _open(tester, schema: schema);
      expect(_order, findsNothing);
    });
  }
}
