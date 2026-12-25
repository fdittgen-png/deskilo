// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T3 -- only the installation's operator finds the Diagnostics page on the places page, and it opens there: behind
// the three dots of the page, where its rare tools stand.
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/workspace/domain/instance_responsibles.dart';
import 'package:deskilo/features/workspace/providers/instance_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_app.dart';

Future<void> _open(WidgetTester tester, InstanceResponsibles who) async {
  final router = await pumpMeApp(
    tester,
    extraOverrides: [
      personalShellEnabledProvider.overrideWithValue(true),
      instanceResponsiblesProvider.overrideWith((ref) async => who),
    ],
  );
  await goTo(tester, router, '/me/spaces');
  await tester.tap(find.byKey(const ValueKey('my-spaces-more')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('my-spaces-create')), findsOneWidget, reason: 'the menu is open');
}

void main() {
  testWidgets(
    'the operator finds Diagnostics on the places page, and it opens',
    (tester) async {
      await _open(
        tester,
        const InstanceResponsibles(you: InstanceRole.delegate),
      );
      final entry = find.byKey(const ValueKey('my-spaces-diagnostics'));
      expect(entry, findsOneWidget);
      expect(find.byKey(const ValueKey('my-spaces-national-channels')), findsOneWidget);
      await tester.ensureVisible(entry);
      await tester.tap(entry);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('diagnostics-tab-performance')),
        findsOneWidget,
      );
    },
  );

  testWidgets('anyone else does not', (tester) async {
    await _open(tester, const InstanceResponsibles());
    expect(find.byKey(const ValueKey('my-spaces-diagnostics')), findsNothing);
    expect(find.byKey(const ValueKey('my-spaces-national-channels')), findsNothing);
  });
}
