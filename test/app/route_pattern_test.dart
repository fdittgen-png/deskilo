// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the trace writes down about where a person was: the pattern of the page, never an id.
import 'package:deskilo/app/route_ownership.dart' show currentPatternOf;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('the page is named by its pattern, opened or pushed, without its ids', (tester) async {
    final router = GoRouter(
      initialLocation: '/members',
      routes: [
        ShellRoute(
          builder: (_, _, child) => child,
          routes: [
            GoRoute(
              path: '/members',
              builder: (_, _) => const Text('list'),
              routes: [GoRoute(path: ':id', builder: (_, _) => const Text('person'))],
            ),
          ],
        ),
        GoRoute(path: '/invoices/:number', builder: (_, _) => const Text('invoice')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(currentPatternOf(router), '/members');

    router.go('/members/4f0c9a?tab=ada');
    await tester.pumpAndSettle();
    expect(currentPatternOf(router), '/members/:id');

    router.push<void>('/invoices/INV-7').ignore();
    await tester.pumpAndSettle();
    expect(currentPatternOf(router), '/invoices/:number');

    router.go('/nowhere/ada');
    await tester.pumpAndSettle();
    expect(currentPatternOf(router), isNull);
  });
}
