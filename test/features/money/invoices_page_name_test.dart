// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the invoices is called by its entry in the menu for whoever reads
// the invoices of the customers, also without the right to issue one, and "My
// invoices" only for somebody who finds their own there: on a phone, on a
// tablet and at the desk, in the bar and in the window's title.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/ui/kit/page_title.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

/// What the page of the invoices calls itself to somebody who holds [held], and the place its window names.
Future<({String page, String window})> _named(
  WidgetTester tester,
  Set<WorkspacePermission> held,
  double width,
) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {for (final f in WorkspaceFeature.values) f.name: true},
  );
  workspace.myMember = workspace.myMember.copyWith(
    isAdmin: false,
    isOwner: false,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        enabledFeaturesSyncProvider.overrideWithValue(
          effectiveFeatures(WorkspaceFeature.values.toSet()),
        ),
        myPermissionsProvider.overrideWithValue(held),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider)
      .go('/invoices');
  await tester.pumpAndSettle();
  final title = find.descendant(
    of: find.byType(AppBar),
    matching: find.byType(PageTitle),
  );
  final named = (
    page: tester.widget<PageTitle>(title.last).text,
    window: tester
        .widget<Title>(find.byKey(const ValueKey('window-title')))
        .title
        .split(' — ')
        .first,
  );
  await tester.pumpWidget(const SizedBox());
  return named;
}

void main() {
  testWidgets(
    'who reads the invoices of the customers has the page of the menu',
    (tester) async {
      for (final width in const [390.0, 820.0, 1280.0]) {
        final named = await _named(tester, {
          WorkspacePermission.viewFinances,
        }, width);
        expect(named, (page: 'Invoices', window: 'Invoices'), reason: '$width');
      }
    },
  );

  testWidgets('who finds only their own there has My invoices', (tester) async {
    for (final width in const [390.0, 820.0, 1280.0]) {
      final named = await _named(tester, {
        WorkspacePermission.viewMyMoney,
      }, width);
      expect(named.page, 'My invoices', reason: '$width');
    }
  });
}
