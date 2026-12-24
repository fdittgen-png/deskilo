// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4695 -- an unknown deep link (#/billing/customers) once landed on Reserve without a word. It now opens a page that
// names the address and leads back to where the app opens; at the desk the menu stays beside it.
import 'package:deskilo/app/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<GoRouter> _pump(WidgetTester tester, Size size, {String? cold}) async {
  // a cold load: the address typed into the bar is the platform's first route
  if (cold != null) {
    tester.binding.platformDispatcher.defaultRouteNameTestValue = cold;
    addTearDown(
      tester.binding.platformDispatcher.clearDefaultRouteNameTestValue,
    );
  }
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  return GoRouter.of(tester.element(find.byType(Scaffold).first));
}

String _path(GoRouter router) => router.routeInformationProvider.value.uri.path;

void main() {
  for (final (size, desk) in const [
    (Size(390, 844), false),
    (Size(1440, 900), true),
  ]) {
    testWidgets(
      'at ${size.width.toInt()} wide an unknown address names itself and leads back',
      (tester) async {
        final router = await _pump(tester, size);
        router.go('/billing/customers');
        await tester.pumpAndSettle();

        expect(
          _path(router),
          '/billing/customers',
          reason: 'the address stays as asked',
        );
        expect(_key('not-found'), findsOneWidget);
        expect(find.text('Page not found'), findsWidgets);
        expect(find.text('/billing/customers'), findsOneWidget);
        expect(
          _key('shell-sidebar'),
          desk ? findsOneWidget : findsNothing,
          reason: 'at the desk the menu stays beside it',
        );

        await tester.tap(_key('not-found-home'));
        await tester.pumpAndSettle();
        expect(_path(router), '/calendar', reason: 'the start page of who runs this business');
        expect(tester.takeException(), isNull);
      },
    );
  }

  // #4695 part 2 -- the address typed into the bar and loaded cold: the page and its way back are in the desk, menu
  // beside them, never the framed column of a page off the desk
  testWidgets(
    'a cold load of an unknown address at 1440 is the desk with its menu, and so is the way back',
    (tester) async {
      final router = await _pump(
        tester,
        const Size(1440, 900),
        cold: '/billing/customers',
      );
      expect(_path(router), '/billing/customers');
      expect(_key('not-found'), findsOneWidget);
      expect(_key('shell-sidebar'), findsOneWidget);
      await tester.tap(_key('not-found-home'));
      await tester.pumpAndSettle();
      expect(_path(router), '/calendar', reason: 'the start page of who runs this business');
      expect(_key('shell-sidebar'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
