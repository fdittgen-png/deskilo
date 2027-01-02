// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sheet opened on a tab of the desk darkens everything beside the navigation once, to both edges of the window: the
// room a page leaves free at its sides is not a bright strip, and a click there closes the sheet as anywhere else.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/ui/app_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('a sheet of a tab darkens the whole window once, and Escape or a click beside it closes it', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(overrides: [...standardTestOverrides(), newMe()], child: const DeskiloApp()));
    await tester.pumpAndSettle();
    final router = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider);
    for (final tab in ['/reserve', '/calendar']) {
      for (final byKey in [true, false]) {
        router.go(tab);
        await tester.pumpAndSettle();
        unawaited(showAppSheet<void>(
          context: tester.element(find.byType(Scaffold).last),
          builder: (_) => const SizedBox(height: 200, child: Text('the sheet')),
        ));
        await tester.pumpAndSettle();
        final barrier = find.byWidgetPredicate((w) => w is ModalBarrier && w.color != null);
        final page = tester.getRect(_key('desk-navigation'));
        expect(barrier, findsOneWidget, reason: tab);
        expect(tester.getRect(barrier).right, 1440, reason: tab);
        expect(tester.getRect(barrier).left, closeTo(page.right, 2), reason: '$tab: no bright strip beside the navigation');
        if (byKey) {
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        } else {
          await tester.tapAt(const Offset(1435, 500));
        }
        await tester.pumpAndSettle();
        expect(find.text('the sheet'), findsNothing, reason: tab);
        expect(router.state.uri.path, tab);
      }
    }
  });
}
