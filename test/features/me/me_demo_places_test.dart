// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4832 item 4 -- in Me › My places a Demo business reads as the Demo: its row says "Demo", never "Real bookings and
// invoices", and its menu names no server. Outside the Demo a real business has no mark, and its menu names the server.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/presentation/demo_environment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';
import 'me_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _places(WidgetTester tester, {required bool demo}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = ProviderScope(
    overrides: [...standardTestOverrides(workspace: twoSpaces()), oldMe()],
    child: const DeskiloApp(),
  );
  await tester.pumpWidget(
    demo
        ? DemoEnvironment(
            persona: DemoPersona.member,
            onReset: () {},
            onViewAs: (_) {},
            onLeave: () {},
            child: app,
          )
        : app,
  );
  await tester.pumpAndSettle();
  final router = GoRouter.of(tester.element(find.byType(Scaffold).first));
  await goTo(tester, router, '/me');
  await tester.tap(_key('space-menu-space:ws-1'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a Demo business says Demo and names no server', (tester) async {
    await _places(tester, demo: true);
    expect(find.text('Real bookings and invoices'), findsNothing);
    expect(
      find.descendant(
        of: _key('me-space-pair-ws-1'),
        matching: find.text('Demo'),
      ),
      findsOneWidget,
    );
    expect(_key('space-menu-space:ws-1-host'), findsNothing);
  });

  testWidgets('a real business alone has no mark and names its server', (tester) async {
    await _places(tester, demo: false);
    expect(find.text('Real bookings and invoices'), findsNothing);
    expect(
      find.descendant(of: _key('me-space-pair-ws-1'), matching: find.textContaining('Test business')),
      findsNothing,
    );
    expect(_key('space-menu-space:ws-1-host'), findsOneWidget);
  });
}
