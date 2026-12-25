// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names under the signs of the bar on a phone stay whole: the open one is bolder and so wider than the others, and
// large words are made to fit their fifth of the bar.
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/no_my_sessions.dart';
import 'me_app.dart';

void main() {
  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('no name of the bar is cut at 390 with large words, in $locale', (tester) async {
      tester.platformDispatcher
        ..textScaleFactorTestValue = 1.3
        ..localesTestValue = [locale];
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final router = await pumpMeApp(
        tester,
        workspace: twoSpaces(),
        size: const Size(390, 844),
        opensOnPlan: false,
        extraOverrides: [personalShellEnabledProvider.overrideWithValue(true), noMySessions],
      );
      await goTo(tester, router, '/me/messages');
      final names = find.descendant(
        of: find.byKey(const ValueKey('me-bar')),
        matching: find.byWidgetPredicate((w) => w is Text && w.data != null),
      );
      expect(names, findsAtLeastNWidgets(5));
      for (final name in names.evaluate()) {
        final words = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.byWidget(name.widget), matching: find.byType(RichText)),
        );
        expect(words.didExceedMaxLines, isFalse, reason: (name.widget as Text).data);
      }
    });
  }
}
