// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On a large window a record or a step of the setup guide is drawn by the
// page that lists it. Pushed from any other page there is no such page under
// it: then it is a page of its own, never an address without a body.
import 'package:deskilo/core/navigation/list_detail_route.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_desk.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/pump_app.dart';

/// A page with [name] as its whole body.
Widget _page(String name) => Scaffold(body: Text(name));

/// An overview, a list with its records and the setup guide with its steps, on a window of 1440 points.
Future<GoRouter> _open(WidgetTester tester, String at) async {
  tester.view
    ..physicalSize = const Size(1440, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [
      GoRoute(path: '/overview', builder: (_, _) => _page('overview')),
      GoRoute(
        path: '/list',
        builder: (_, _) => Scaffold(
          body: OpenRecord(listPath: '/list', builder: (_, id) => Text('list with ${id ?? 'nothing'}')),
        ),
        routes: [
          GoRoute(
            path: ':id',
            pageBuilder: (context, state) => recordPage(context, state, (id) => _page('record $id alone')),
          ),
        ],
      ),
      GoRoute(
        path: '/setup',
        builder: (_, _) => _page('guide'),
        routes: [
          GoRoute(
            path: 'step/:id',
            pageBuilder: (context, state) =>
                setupPage(context, state, _page('step ${state.pathParameters['id']} alone')),
          ),
        ],
      ),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(tester, null, router: router);
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('a step pushed from the overview draws its page, and Back returns to the overview', (tester) async {
    final router = await _open(tester, '/overview');
    router.push('/setup/step/places').ignore();
    await tester.pumpAndSettle();
    expect(find.text('step places alone'), findsOneWidget);
    expect(find.text('overview'), findsNothing);
    expect(listUnderTop(router), isFalse);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('overview'), findsOneWidget);
  });

  testWidgets('a record pushed from the overview draws its page, and so does the next one over it', (tester) async {
    final router = await _open(tester, '/overview');
    router.push('/list/a').ignore();
    await tester.pumpAndSettle();
    expect(find.text('record a alone'), findsOneWidget);
    router.push('/list/b').ignore();
    await tester.pumpAndSettle();
    expect(find.text('record b alone'), findsOneWidget);
  });

  testWidgets('over its list, or over another record beside it, a record stays beside the list', (tester) async {
    final router = await _open(tester, '/list');
    router.push('/list/a').ignore();
    await tester.pumpAndSettle();
    expect(find.text('list with a'), findsOneWidget);
    router.push('/list/b').ignore();
    await tester.pumpAndSettle();
    expect(find.text('list with b'), findsOneWidget);
    expect(listUnderTop(router), isTrue);
    router.go('/setup/step/places');
    await tester.pumpAndSettle();
    expect(find.text('guide'), findsOneWidget);
  });
}
