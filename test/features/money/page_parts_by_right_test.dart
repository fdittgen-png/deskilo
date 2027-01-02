// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A part of a page that needs a right of its own is drawn, and asked of the server, only for whoever holds that right.
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/money/domain/recorded_payments.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/held_uses_tile.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Payments nobody of the test may read; it counts who asks.
class _ClosedPayments implements RecordedPaymentsRepository {
  int asked = 0;

  @override
  Future<RecordedPaymentsPage> page(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
    RecordedPaymentsCursor? after,
    int? limit,
  }) {
    asked++;
    throw StateError('closed to this person');
  }
}

/// Opens the invoices for somebody who holds [rights].
Future<_ClosedPayments> _openInvoices(WidgetTester tester, Set<WorkspacePermission> rights) async {
  final payments = _ClosedPayments();
  final router = GoRouter(
    initialLocation: '/invoices',
    routes: [
      GoRoute(
        path: '/invoices',
        builder: (_, _) => const InvoicingHomeScreen(more: [], isEu: true, showMemberNames: true),
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: const Size(1440, 1200),
    overrides: [
      ...standardTestOverrides(
        auth: FakeAuthRepository.signedIn(),
        workspace: FakeWorkspaceRepository.withWorkspace(),
        recordedPayments: payments,
      ),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      myPermissionsProvider.overrideWithValue(rights),
    ],
  );
  await tester.pumpAndSettle();
  return payments;
}

Member _member(String id) => Member(
  id: id,
  workspaceId: 'ws-1',
  userId: 'user-$id',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

/// Opens the page of [memberId] for the member "me" who holds [rights].
Future<void> _openMember(WidgetTester tester, String memberId, Set<WorkspacePermission> rights) async {
  final workspace = FakeWorkspaceRepository.withWorkspace()
    ..myMember = _member('me')
    ..otherMembers.add(_member('ben'))
    ..memberNames = {'me': 'Flo', 'ben': 'Ben'};
  await pumpApp(
    tester,
    MemberPage(memberId: memberId),
    size: const Size(800, 3000),
    overrides: [
      ...standardTestOverrides(workspace: workspace),
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.useCatalogue}),
      myPermissionsProvider.overrideWithValue(rights),
    ],
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('who issues invoices without the finances sees no figure of the payments and no failed part', (tester) async {
    final payments = await _openInvoices(tester, {WorkspacePermission.issueInvoices});
    expect(payments.asked, 0);
    expect(find.textContaining('Received in'), findsNothing);
    expect(find.textContaining('Invoiced in'), findsWidgets);
    expect(find.textContaining('received payments'), findsNothing);
  });

  testWidgets('who reads the finances is told when the payments could not be read', (tester) async {
    final payments = await _openInvoices(tester, {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances});
    expect(payments.asked, greaterThan(0));
  });

  testWidgets('what a person holds stands on their page for themselves, the finances and the services', (tester) async {
    await _openMember(tester, 'ben', {WorkspacePermission.manageMembers});
    expect(find.byType(HeldUsesTile), findsNothing);
    await _openMember(tester, 'ben', {WorkspacePermission.manageMembers, WorkspacePermission.manageServices});
    expect(find.byType(HeldUsesTile), findsOneWidget);
    await _openMember(tester, 'me', const {});
    expect(find.byType(HeldUsesTile), findsOneWidget);
  });
}
