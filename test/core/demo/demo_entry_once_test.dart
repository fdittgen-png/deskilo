// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 9 (#4824) -- the Demo's entry says what it is once, with one start action, at the desk and on a phone:
// no sheet repeats the page.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

void main() {
  for (final width in [1440.0, 390.0]) {
    testWidgets('one message, one start action at ${width.toInt()} dp', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: standardTestOverrides(),
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
          .read(routerProvider)
          .go('/demo');
      await tester.pumpAndSettle();

      expect(
        find.text(AppLocalizationsEn().demoEntryTitle),
        findsOneWidget,
        reason: 'said once',
      );
      expect(
        find.byKey(const Key('demo-entry-start')),
        findsOneWidget,
        reason: 'one start action',
      );
      expect(
        find.byType(BottomSheet),
        findsNothing,
        reason: 'no sheet repeats the page',
      );
    });
  }
}
