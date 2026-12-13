// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4935 -- from the large window class what needs the person stands to the right of the figures; on a phone it stays
// above them.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

Future<void> _overview(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 2400);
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
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider)
      .go('/workspace-overview');
  await tester.pumpAndSettle();
}

void main() {
  const attention = ValueKey('overview-attention');
  const figures = ValueKey('overview-indicators');

  testWidgets(
    'at the desk what needs you is beside the figures, on their right',
    (tester) async {
      await _overview(tester, 1440);
      expect(
        find.byKey(const ValueKey('overview-side-by-side')),
        findsOneWidget,
      );
      expect(
        tester.getTopLeft(find.byKey(attention)).dx,
        greaterThan(tester.getTopLeft(find.byKey(figures)).dx),
      );
    },
  );

  testWidgets('on a phone what needs you comes first, above the figures', (
    tester,
  ) async {
    await _overview(tester, 390);
    expect(find.byKey(const ValueKey('overview-side-by-side')), findsNothing);
    expect(
      tester.getTopLeft(find.byKey(attention)).dy,
      lessThan(tester.getTopLeft(find.byKey(figures)).dy),
    );
  });
}
