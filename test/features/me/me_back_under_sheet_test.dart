// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ways back that stand in a page's head: the one of a page opened by a link stays while a sheet or a question lies over
// the page, and where all of Me was opened over a business its shell leads back there.
import 'package:deskilo/core/ui/kit/page_back_button.dart';
import 'package:deskilo/core/ui/open_modal.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_app.dart';

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    final width = size.width.toInt();

    testWidgets('at $width: a page opened by a link keeps its way back under a question', (tester) async {
      final router = await pumpMeApp(tester, size: size);
      await goTo(tester, router, '/p/user-9');
      final back = find.byType(PageBackButton), at = tester.getRect(back);
      showAppDialog<void>(
        context: tester.element(back),
        builder: (_) => const AlertDialog(content: Text('A question')),
      ).ignore();
      await tester.pumpAndSettle();
      expect(find.text('A question'), findsOneWidget);
      expect(back, findsOneWidget);
      expect(tester.getRect(back), at);
    });

    testWidgets('at $width: Messages opened over a business lead back to it', (tester) async {
      final router = await pumpMeApp(
        tester,
        size: size,
        extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
      );
      final business = await goTo(tester, router, '/settings');
      await pushTo(tester, router, '/me/messages');
      final back = find.byKey(const ValueKey('me-shell-back'));
      expect(back, findsOneWidget);
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(router.state.uri.path, business);
      expect(back, findsNothing);
    });
  }
}
