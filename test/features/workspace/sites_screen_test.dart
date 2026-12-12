// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 — the sites page: a sites read that failed reaches the records
// table as failed with Try again, never as "no site"; a levels read that
// failed says so below the table, never as "no level to place"; Try again
// reads each again.
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/presentation/screens/sites_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_directory_providers.dart';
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
        ...standardTestOverrides(),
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

void main() {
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
