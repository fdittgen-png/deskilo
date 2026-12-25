// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Pages of Me opened over a page of a business: each has a way back to that page, at every width, and Me can be opened
// over itself as often as its links are followed.
import 'dart:async';

import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/no_my_sessions.dart';
import 'me_app.dart';

/// The app on the members of a business, the personal shell on.
Future<GoRouter> _business(WidgetTester tester, Size size) async {
  final router = await pumpMeApp(
    tester,
    workspace: twoSpaces(),
    size: size,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true), noMySessions],
  );
  await goTo(tester, router, '/members');
  return router;
}

/// The way back of the page in front, whichever head draws it.
Finder _back() => find.byType(BackButtonIcon).hitTestable();

void main() {
  for (final width in const [390.0, 800.0, 1440.0]) {
    for (final page in const ['/linked-accounts', '/me/account/privacy', '/me/account/personal', '/me/formats']) {
      testWidgets('at ${width.toInt()} $page has a way back to the business', (tester) async {
        final router = await _business(tester, Size(width, 900));
        final below = router.state.uri.path;
        await pushTo(tester, router, page);
        expect(tester.takeException(), isNull);
        expect(_back(), findsOneWidget);
        await tester.tap(_back());
        await tester.pumpAndSettle();
        expect(router.state.uri.path, below);
      });
    }
  }

  for (final (name, pages) in const [
    ('Today twice and then my places', ['/me', '/me', '/profiles']),
    ('my data twice', ['/me/data', '/me/data']),
    ('messages and my data', ['/me/messages', '/me/data?view=finances', '/account-activity']),
    ('my data, a page of the business and my data again', ['/me/data', '/settings', '/me/data']),
    ('Today, the help and then messages', ['/me', '/help', '/me/messages', '/members', '/me']),
  ]) {
    testWidgets('$name open over a business, and the way back leads to it', (tester) async {
      final router = await _business(tester, const Size(1440, 900));
      final below = router.state.uri.path;
      for (final page in pages) {
        unawaited(router.push(page));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: page);
      }
      for (var i = 0; i < pages.length && router.state.uri.path != below; i++) {
        router.pop();
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
      expect(router.state.uri.path, below);
    });
  }
}
