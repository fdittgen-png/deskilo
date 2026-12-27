// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lease shows the line about its rent, as the app wires it: on a lease that runs, for whoever may read both, and read
// again after the bills of the rent were open.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_sheet.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation_rules.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/cost_allocation_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// A lease that is only a draft.
final _draft = PremisesLease.fromJson(const {
  'id': 'draft-1', 'revision': 1, 'status': 'draft', 'premises': 'Quai Bas', 'supplier_id': 's-1', 'supplier_name': 'Lessor',
  'starts_on': '2026-01-01', 'terms': <Object?>[], 'places': <Object?>[],
});

/// Answers that no rule spreads the rent, and keeps which leases were asked for.
class _Spread implements CostAllocationRepository {
  final asked = <String>[];

  @override
  Future<LeaseRentSpread> rentSpread(String workspaceId, String leaseId) async {
    asked.add('$workspaceId $leaseId');
    return const LeaseRentSpread(state: RentSpreadState.none);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Shows the running lease of the Demo's reference business and a draft to somebody with the rights [may].
Future<_Spread> _pump(WidgetTester tester, Set<WorkspacePermission> may) async {
  final spread = _Spread();
  final figures = DemoFixture.build().stores.at(DemoSpaceKey.home).figures;
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      premisesLeaseRepositoryProvider.overrideWithValue(figures.contracts.lease),
      leaseCommitmentRepositoryProvider.overrideWithValue(figures.commitments),
      premisesLeasesProvider.overrideWith((ref, ws) async => [...await figures.contracts.lease.fetchLeases(ws), _draft]),
      costAllocationRepositoryProvider.overrideWithValue(spread),
      myPermissionsProvider.overrideWithValue(may),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.premisesLease, WorkspaceFeature.purchaseAnalytics}),
    ],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(child: PremisesLeaseView(workspaceId: 'ws-1', currencyCode: 'EUR', canManage: false)),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return spread;
}

void main() {
  testWidgets('a running lease has the line, a draft has none, and the bills of the rent have it read again', (tester) async {
    final spread = await _pump(tester, const {WorkspacePermission.viewFinances, WorkspacePermission.viewAnalytics});
    expect(find.byKey(const ValueKey('lease-rent-spread-demo-lease-premises')), findsOneWidget);
    expect(find.byKey(const ValueKey('lease-draft-1')), findsOneWidget);
    expect(spread.asked, ['ws-1 demo-lease-premises'], reason: 'nothing is asked for a draft');
    final bills = find.byKey(const ValueKey('lease-commitments-demo-lease-premises'));
    await tester.ensureVisible(bills);
    await tester.tap(bills);
    await tester.pumpAndSettle();
    expect(spread.asked, hasLength(1));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(spread.asked, ['ws-1 demo-lease-premises', 'ws-1 demo-lease-premises']);
  });

  testWidgets('whoever may not read the cost figures sees the lease without the line', (tester) async {
    final spread = await _pump(tester, const {WorkspacePermission.viewFinances, WorkspacePermission.manageLease});
    expect(find.byKey(const ValueKey('lease-demo-lease-premises')), findsOneWidget);
    expect(find.byKey(const ValueKey('lease-rent-spread-demo-lease-premises')), findsNothing);
    expect(spread.asked, isEmpty);
  });
}
