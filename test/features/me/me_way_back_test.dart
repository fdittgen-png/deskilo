// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A page of Me opened by a link has nothing below it to go back to. It still shows a way back, and that way leads to Me,
// not into a business. Inside Me's own shell its destinations are the way, so no page there shows a second one.
import 'package:deskilo/core/ui/kit/page_back_button.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/which_me.dart';
import 'me_app.dart';

/// A phone and a desk.
const _windows = [Size(390, 844), Size(1440, 900)];

void main() {
  for (final size in _windows) {
    final width = size.width.toInt();

    for (final link in const ['/me/formats', '/p/user-9']) {
      testWidgets('at $width: $link opened by a link has a way back, and it leads to Me', (tester) async {
        final router = await pumpMeApp(tester, size: size, extraOverrides: [oldMe()]);
        expect(await goTo(tester, router, link), link);

        final back = find.byType(PageBackButton);
        expect(back, findsOneWidget);
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(router.state.uri.path, '/me');
      });
    }

    testWidgets('at $width: with the new Me a public profile opened by a link leads to Me as well', (tester) async {
      final router = await pumpMeApp(
        tester,
        size: size,
        extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
      );
      expect(await goTo(tester, router, '/p/user-9'), '/p/user-9');

      await tester.tap(find.byType(PageBackButton));
      await tester.pumpAndSettle();
      expect(router.state.uri.path, '/me');
    });

    testWidgets('at $width: a page opened over another one goes back to that one', (tester) async {
      final router = await pumpMeApp(tester, size: size, extraOverrides: [oldMe()]);
      await goTo(tester, router, '/me?tab=discover');
      await pushTo(tester, router, '/p/user-9');
      expect(find.byType(PageBackButton), findsNothing, reason: 'the page below is its way back');

      await tester.tap(find.byKey(const ValueKey('me-page-back')));
      await tester.pumpAndSettle();
      expect(router.state.uri.toString(), '/me?tab=discover');
    });

    for (final shell in const [false, true]) {
      testWidgets('at $width: the destinations of Me show no way back, new Me: $shell', (tester) async {
        final router = await pumpMeApp(
          tester,
          size: size,
          extraOverrides: [personalShellEnabledProvider.overrideWithValue(shell)],
        );
        for (final link in shell
            ? const ['/me', '/me/spaces', '/me/messages', '/me/discover', '/me/data']
            : const ['/me', '/me?tab=discover', '/me?tab=messages', '/me?tab=me']) {
          await goTo(tester, router, link);
          expect(find.byType(PageBackButton), findsNothing, reason: link);
          expect(find.byKey(const ValueKey('me-page-back')), findsNothing, reason: link);
        }
      });
    }
  }
}
