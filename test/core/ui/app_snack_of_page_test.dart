// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A notice that belongs to its page goes when the person opens another one, by
// a link, a push or a way back; another query of the same page, or a sheet over
// it, leaves it. A notice that belongs to none stays wherever they go, and is
// left alone when the one beside it goes. Raised by a page that closes in the
// same step, it belongs to the page it is read on.
import 'dart:async';

import 'package:deskilo/core/trace/refusal_action.dart';
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _way = RefusalAction.open('Switch it on', '/features', ofPage: true);

Future<GoRouter> _pump(WidgetTester tester) async {
  final router = GoRouter(
    initialLocation: '/start',
    routes: [
      for (final path in ['/start', '/other', '/features'])
        GoRoute(
          path: path,
          builder: (_, _) => Scaffold(body: Text(path)),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(MaterialApp.router(routerConfig: router));
  await tester.pumpAndSettle();
  return router;
}

/// Does [act] and lets the page and the notices come to rest.
Future<void> _after(WidgetTester tester, void Function() act) async {
  act();
  await tester.pumpAndSettle();
}

BuildContext _at(GoRouter router) =>
    router.routerDelegate.navigatorKey.currentContext!;

void main() {
  testWidgets('it goes with its page, whichever way the person leaves', (
    tester,
  ) async {
    final router = await _pump(tester);
    for (final leave in <void Function()>[
      () => router.go('/other'),
      () => unawaited(router.push('/other')),
    ]) {
      await _after(tester, () => router.go('/start'));
      await _after(
        tester,
        () => AppSnack.info(_at(router), 'off', wayOut: _way),
      );
      await _after(tester, () => router.go('/start?view=week'));
      expect(find.text('off'), findsOneWidget);
      await _after(tester, leave);
      expect(find.text('off'), findsNothing);
    }
    await _after(
      tester,
      () => AppSnack.info(_at(router), 'only here', ofPage: true),
    );
    await _after(tester, router.pop);
    expect(find.text('only here'), findsNothing);
  });

  testWidgets('one of no page stays where the person goes', (tester) async {
    final router = await _pump(tester);
    await _after(
      tester,
      () => AppSnack.error(
        _at(router),
        'kept',
        wayOut: const RefusalAction.open('Open', '/features'),
      ),
    );
    await _after(tester, () => router.go('/other'));
    expect(find.text('kept'), findsOneWidget);
  });

  testWidgets('the notice queued behind it is shown when it goes', (
    tester,
  ) async {
    final router = await _pump(tester);
    AppSnack.info(_at(router), 'only here', ofPage: true);
    await tester.pump();
    AppSnack.success(_at(router), 'saved');
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('saved'), findsNothing);
    await _after(tester, () => router.go('/other'));
    expect(find.text('only here'), findsNothing);
    expect(find.text('saved'), findsOneWidget);
  });

  testWidgets(
    'raised by a page that closes in the same step, it is read on the page below',
    (tester) async {
      final router = await _pump(tester);
      await _after(tester, () => unawaited(router.push('/other')));
      AppSnack.info(_at(router), 'off', wayOut: _way);
      await _after(tester, router.pop);
      expect(find.text('off'), findsOneWidget);
      await tester.tap(find.text('Switch it on'));
      await tester.pumpAndSettle();
      expect(find.text('/features'), findsOneWidget);
      expect(find.text('off'), findsNothing);
    },
  );
}
