// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Overview shows the first five lines of What needs you and "All (n)",
// which opens the whole list; n counts the lines of work, as the menu entry
// and the list's summary do. While the decision surface is off the list has
// no page, so the Overview offers no way to it.
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_overview_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/attention_lines.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/overview_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/overview_more.dart';

final _now = DateTime.utc(2026, 12, 21, 9);

/// Seven decisions waiting for the person, a day apart.
final _lines = rankAttention([
  for (var i = 0; i < 7; i++)
    Attention(
      kind: AttentionKind.person,
      subject: 'member_join',
      action: AttentionAction.decide,
      waitingSince: _now.subtract(Duration(days: i)),
      record: 'event-$i',
    ),
]);

/// Every count of the space is [count].
class _Count implements OverviewKpiRepository {
  const _Count(this.count);

  final int count;

  @override
  Future<OverviewFigure> figure(
    String workspaceId,
    String kpiId, {
    required String fromMonth,
    required String toMonth,
  }) async => overviewFigureFromJson({
    'value': count,
    'count': count,
    'computed_at': '2026-12-21T09:00:00Z',
  });
}

/// The Overview under a router that knows /attention, with the decision
/// surface on or off; returns the paths opened.
///
/// [pendingInSpace] is what waits in the whole space, read by a person who may
/// read the analytics; null for one who may not.
Future<List<String>> _pump(WidgetTester tester, {required bool surface, int? pendingInSpace}) async {
  tester.view.physicalSize = const Size(400, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const WorkspaceOverviewScreen(),
      ),
      GoRoute(
        path: '/attention',
        builder: (context, state) {
          opened.add('/attention');
          return const Scaffold();
        },
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(),
        ),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.workspaceOverview,
          if (surface) WorkspaceFeature.decisionSurface,
        }),
        myPermissionsProvider.overrideWithValue({
          if (pendingInSpace != null) WorkspacePermission.viewAnalytics,
        }),
        overviewKpiRepositoryProvider.overrideWithValue(_Count(pendingInSpace ?? 0)),
        attentionProvider.overrideWith((ref) async => _lines),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

void main() {
  testWidgets('the first five lines, then All (n), which opens the list', (
    tester,
  ) async {
    final opened = await _pump(tester, surface: true);
    for (var i = 0; i < AttentionPreview.shown; i++) {
      expect(find.byKey(ValueKey('overview-attention-$i')), findsOneWidget);
    }
    expect(
      find.byKey(const ValueKey('overview-attention-${AttentionPreview.shown}')),
      findsNothing,
      reason: 'the Overview is a glance; the list is its own page',
    );
    final all = find.byKey(AttentionPreview.allKey);
    expect(find.descendant(of: all, matching: find.text('All (7)')),
        findsOneWidget);

    await tester.ensureVisible(all);
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(opened, ['/attention']);
  });

  testWidgets('with the decision surface off the list has no page: no All', (
    tester,
  ) async {
    await _pump(tester, surface: false);
    expect(find.byKey(const ValueKey('overview-attention-0')), findsOneWidget);
    expect(find.byKey(AttentionPreview.allKey), findsNothing);
  });

  testWidgets('nothing waits in the space while work waits on the person: no sentence says nothing waits', (
    tester,
  ) async {
    const space = ValueKey('overview-attention-space');
    await _pump(tester, surface: true, pendingInSpace: 0);
    expect(find.byKey(const ValueKey('overview-attention-0')), findsOneWidget);
    expect(find.byKey(space), findsNothing);
    await openMoreFigures(tester);
    expect(find.byKey(const ValueKey('overview-value-operations.pending_actions_current')), findsOneWidget,
        reason: 'the count itself was read, and is 0');
    expect(find.byKey(space), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _pump(tester, surface: true, pendingInSpace: 2);
    expect(find.byKey(space), findsOneWidget);
  });
}
