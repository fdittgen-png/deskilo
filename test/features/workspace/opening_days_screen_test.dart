// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3631 (studio S2) -- the closure days on their own page: a business that gives sessions but books no places reaches
// them (where the rules for booking places stay closed to it), at the desk and on a phone; with neither, the page is not
// offered.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

Future<void> _open(
  WidgetTester tester,
  String route,
  Set<WorkspaceFeature> features, {
  Size size = const Size(1440, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(features),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route),
  );
  await tester.pumpAndSettle();
}

final _sessionsOnly = {
  for (final f in WorkspaceFeature.values)
    if (f != WorkspaceFeature.placeBooking) f,
};

void main() {
  for (final size in const [Size(1440, 900), Size(390, 844)]) {
    testWidgets(
      'a business that gives sessions and books no places reaches its closure days at ${size.width.toInt()}',
      (tester) async {
        await _open(tester, '/opening-days', _sessionsOnly, size: size);
        expect(
          find.byKey(const ValueKey('opening-days-closures')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the rules for booking places stay closed to it', (tester) async {
    await _open(tester, '/availability', _sessionsOnly);
    expect(find.byKey(const ValueKey('opening-days-closures')), findsNothing);
    expect(find.text('Availability'), findsNothing);
  });

  testWidgets(
    'with neither places nor sessions, the closure days are not offered',
    (tester) async {
      await _open(tester, '/opening-days', {
        for (final f in WorkspaceFeature.values)
          if (f != WorkspaceFeature.placeBooking &&
              f != WorkspaceFeature.sessions)
            f,
      });
      expect(find.byKey(const ValueKey('opening-days-closures')), findsNothing);
    },
  );
}
