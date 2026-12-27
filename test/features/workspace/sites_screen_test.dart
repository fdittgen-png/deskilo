// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 — the sites page: a sites read that failed reaches the records
// table as failed with Try again, never as "no site"; a levels read that
// failed says so below the table, never as "no level to place"; Try again
// reads each again.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/plan/domain/floor_plan_repository.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/domain/workspace_repository.dart';
import 'package:deskilo/features/workspace/presentation/screens/sites_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _sites = [
  Site(id: 'site-1', workspaceId: 'ws-1', name: 'Main', isDefault: true),
  Site(id: 'site-2', workspaceId: 'ws-1', name: 'Annex'),
];

const _levels = [
  Level(id: 'level-1', workspaceId: 'ws-1', name: 'Ground', sortOrder: 0),
];

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _pump(
  WidgetTester tester, {
  int failSites = 0,
  int failLevels = 0,
  WorkspaceRepository? workspace,
  FloorPlanRepository? floors,
}) async {
  var sitesLeft = failSites;
  var levelsLeft = failLevels;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1200, 1600);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  // no automatic retry: the failed read stays failed until Try again
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(workspace: workspace, floorPlan: floors),
        sitesProvider.overrideWith((ref) async {
          if (sitesLeft > 0) {
            sitesLeft--;
            throw const PostgrestException(message: 'down');
          }
          return _sites;
        }),
        levelsProvider.overrideWith((ref) async {
          if (levelsLeft > 0) {
            levelsLeft--;
            throw const PostgrestException(message: 'down');
          }
          return _levels;
        }),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: SitesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The refusal of the server for whoever may not read the leases.
const _covered = PostgrestException(message: 'no', code: DkCode.dkg11, details: '{"field": "site_id", "reason": "covered"}');

/// A plan whose floors stay where they are.
class _HeldFloors extends FakeFloorPlanRepository {
  @override
  Future<void> setLevelSite(String levelId, String? siteId, {DateTime? from}) async => throw _covered;
}

/// A business whose sites cannot be deleted, and none made the default one.
class _HeldSites extends FakeWorkspaceRepository {
  _HeldSites() : super(workspaces: FakeWorkspaceRepository.withWorkspace().workspaces);

  @override
  Future<void> deleteSite(String siteId) async => throw _covered;

  @override
  Future<String> upsertSite(String workspaceId, Site site, {bool isNew = false}) async => throw _covered;
}

void main() {
  testWidgets('a floor, a site to delete and a new default site that a lease holds back say why in words', (tester) async {
    await _pump(tester, workspace: _HeldSites(), floors: _HeldFloors());
    // the shell reads the business before any page of it opens
    final app = ProviderScope.containerOf(tester.element(find.byType(SitesScreen)));
    addTearDown(app.listen(currentWorkspaceProvider, (_, _) {}).close);
    await tester.pumpAndSettle();
    final why = find.textContaining('Two running leases would then cover the same place');
    Future<void> said() async {
      expect(why, findsOneWidget);
      ScaffoldMessenger.of(tester.element(find.byType(SitesScreen))).clearSnackBars();
      await tester.pumpAndSettle();
    }

    tester.widget<AppCompactDropdown<String>>(_key('site-level-pick-level-1')).onChanged!('site-2');
    await tester.pumpAndSettle();
    await tester.tap(_key('floor-site-save'));
    await tester.pumpAndSettle();
    // the form stays open and says it there
    expect(why, findsOneWidget);
    Navigator.of(tester.element(_key('floor-site-save'))).pop();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    for (final button in ['site-save', 'site-delete']) {
      await tester.tap(_key('site-site-2'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_key(button));
      await tester.tap(_key(button));
      await tester.pumpAndSettle();
      await said();
    }
  });

  testWidgets('a sites read that failed is failed, not empty; Try again '
      'reads it', (tester) async {
    await _pump(tester, failSites: 1);
    expect(_key('records-failed'), findsOneWidget);
    expect(
      _key('sites-none'),
      findsNothing,
      reason: 'a failure is not "no site"',
    );
    await tester.tap(_key('records-retry'));
    await tester.pumpAndSettle();
    expect(_key('records-failed'), findsNothing);
    expect(find.text('Annex'), findsWidgets);
  });

  testWidgets('a levels read that failed says so, not "no level"; Try again '
      'reads it', (tester) async {
    await _pump(tester, failLevels: 1);
    expect(_key('sites-levels-failed'), findsOneWidget);
    expect(_key('sites-levels'), findsNothing);
    await tester.tap(
      find.descendant(
        of: _key('sites-levels-failed'),
        matching: _key('inline-banner-action'),
      ),
    );
    await tester.pumpAndSettle();
    expect(_key('sites-levels-failed'), findsNothing);
    expect(_key('site-level-level-1'), findsOneWidget);
  });
}
