// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figure of what is left to collect leads somebody who reads the invoices and issues none to those still to be paid, and one
// press shows them all.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/kpi_first_figures.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// An invoice of September, or a credit note where [cents] is below zero.
Invoice _invoice(String id, int cents) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'm-anna',
  number: id.toUpperCase(),
  issuedAt: DateTime.utc(2026, 9, 2),
  period: '2026-09',
  title: 'Invoice',
  lines: const [],
  totalCents: cents,
  currency: 'EUR',
  memberName: 'Anna',
  memberAddress: '',
  workspaceName: 'Atelier',
  workspaceAddress: '',
  issuerName: 'Ada',
  signature: '',
);

/// Opens [address] as somebody who reads the finances of the business and may not issue invoices: one invoice is open, one
/// is paid and one is a credit note that waits for its refund.
Future<void> _open(WidgetTester tester, String address) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final paid = InvoiceMatch(invoiceId: 'i2', paidCents: 2000, resolution: 'exact', matchedAt: DateTime.utc(2026, 9, 9));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: DemoMoney()..invoices.addAll([_invoice('i1', 1000), _invoice('i2', 2000), _invoice('i3', -500)]),
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {for (final f in WorkspaceFeature.values) f.name: true},
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewFinances, WorkspacePermission.viewAnalytics}),
        invoiceMatchesProvider.overrideWith((ref) async => {'i2': paid}),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go(address);
  await tester.pumpAndSettle();
}

Finder _row(String id) => find.byKey(ValueKey('invoice-$id'));

void main() {
  testWidgets('left to collect opens the invoices still to be paid, and one press shows all', (tester) async {
    await _open(tester, biModules.firstWhere((m) => m.id == openReceivablesKpiId).drill!.address);
    expect(_row('i1'), findsOneWidget);
    expect(_row('i2'), findsNothing, reason: 'paid');
    expect(_row('i3'), findsNothing, reason: 'nothing is collected on a credit note');
    await tester.tap(find.byKey(const ValueKey('invoice-filter-clear')));
    await tester.pumpAndSettle();
    for (final id in ['i1', 'i2', 'i3']) {
      expect(_row(id), findsOneWidget, reason: id);
    }
    await tester.tap(find.byKey(const ValueKey('invoice-filter-open')));
    await tester.pumpAndSettle();
    expect(_row('i1'), findsOneWidget);
    expect(_row('i2'), findsNothing);
  });

  testWidgets('the plain address of the invoices shows them all', (tester) async {
    await _open(tester, '/invoices');
    expect(_row('i1'), findsOneWidget);
    expect(_row('i2'), findsOneWidget);
  });
}
