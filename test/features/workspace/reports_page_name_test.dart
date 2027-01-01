// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Below the desk the reports are one page with a tab for each entry the menu
// has for them. The page is called by the entry whose tab is shown, also after
// the reader went on to another tab: the bar, the window's title and the
// address, which a reload opens again, say the same. A tab without an entry
// leaves the page its own name.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/ui/kit/page_title.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

void main() {
  for (final width in const [390.0, 820.0]) {
    testWidgets('at ${width.round()} the page is called by the tab shown', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...standardTestOverrides(
              workspace: FakeWorkspaceRepository.withWorkspace(
                featureFlags: {
                  for (final f in WorkspaceFeature.values) f.name: true,
                },
              ),
            ),
            enabledFeaturesSyncProvider.overrideWithValue(
              effectiveFeatures(WorkspaceFeature.values.toSet()),
            ),
          ],
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      final router = ProviderScope.containerOf(
        tester.element(find.byType(DeskiloApp)),
      ).read(routerProvider);

      void named(String name, String section) {
        final title = find.descendant(
          of: find.byType(AppBar),
          matching: find.byType(PageTitle),
        );
        expect(tester.widget<PageTitle>(title.last).text, name);
        expect(
          tester.widget<Title>(_k('window-title')).title,
          startsWith(name),
        );
        expect(currentRouteOf(router).toString(), '/reports?section=$section');
      }

      router.go('/reports?section=documents');
      await tester.pumpAndSettle();
      named('Workspace documents', 'documents');

      Future<void> choose(String section) async {
        final tab = _k('workspace-section-$section');
        await tester.ensureVisible(tab);
        await tester.pumpAndSettle();
        await tester.tap(tab);
        await tester.pumpAndSettle();
      }

      await choose('finance');
      named('Financial reports', 'finance');
      expect(
        _k('reports-register'),
        findsOneWidget,
        reason: 'the tab stays where the reader went',
      );
      await choose('templates');
      named('Templates', 'templates');
      await choose('analytics');
      named('Reports', 'analytics');
      expect(tester.takeException(), isNull);
    });
  }
}
