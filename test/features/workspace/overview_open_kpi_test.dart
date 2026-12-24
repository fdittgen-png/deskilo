// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4924 -- an indicator chosen on the overview opens business analytics on that
// indicator, asked as the tile asked it (this month); All indicators still opens
// the whole dashboard.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/overview_more.dart';

Future<ProviderContainer> _overview(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1440, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet(),
        ),
        attentionProvider.overrideWith((ref) async => const []),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(DeskiloApp)),
  );
  container.read(routerProvider).go('/workspace-overview');
  await tester.pumpAndSettle();
  await openMoreFigures(tester);
  return container;
}

Uri _at(ProviderContainer c) =>
    c.read(routerProvider).routeInformationProvider.value.uri;

void main() {
  testWidgets('a chosen indicator opens the analysis of that indicator', (
    tester,
  ) async {
    final container = await _overview(tester);
    final tile = find.byWidgetPredicate(
      (w) =>
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('overview-open-'),
    );
    expect(tile, findsWidgets);
    final id = (tester.widget(tile.first).key! as ValueKey<String>).value
        .substring('overview-open-'.length);
    await tester.ensureVisible(tile.first);
    await tester.tap(tile.first);
    await tester.pumpAndSettle();
    expect(_at(container).path, '/bi');
    expect(_at(container).queryParameters['cards'], id);
  });

  testWidgets('All indicators opens the whole dashboard', (tester) async {
    final container = await _overview(tester);
    final all = find.byKey(const ValueKey('overview-all-indicators'));
    await tester.ensureVisible(all);
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(_at(container).path, '/bi');
    expect(_at(container).queryParameters['cards'], isNull);
  });
}
