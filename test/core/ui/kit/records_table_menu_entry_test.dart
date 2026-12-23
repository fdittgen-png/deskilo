// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A main destination keeps its pages while another one is on screen. The
// words typed into a table's filter are for one visit: going to another entry
// of the menu clears them, opening a row and coming back keeps them.
import 'package:deskilo/core/ui/kit/records_table.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/pump_app.dart';

/// A menu of two entries: a table of three names, with a page per name that
/// is under the table's address or pushed over it, and another page.
GoRouter _router() => GoRouter(
  initialLocation: '/names',
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (_, _, shell) => shell,
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/names',
              builder: (context, _) => Scaffold(
                body: RecordsTable<String>(
                  tableId: 'names',
                  rows: const ['Ada', 'Bruno', 'Chiara'],
                  keyOf: (r) => r,
                  searchText: (r) => r,
                  columns: [
                    RecordColumn(
                      id: 'name',
                      label: 'Name',
                      hideable: false,
                      cell: (_, r) => Text(r),
                    ),
                  ],
                  onOpen: (r) => context.push('/names/$r'),
                  cardBuilder: (_, r) => Text(r),
                  empty: const SizedBox(),
                ),
              ),
              routes: [
                GoRoute(
                  path: ':id',
                  builder: (_, state) =>
                      Scaffold(body: Text('page ${state.pathParameters['id']}')),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/other',
              builder: (_, _) => const Scaffold(body: Text('other')),
            ),
          ],
        ),
      ],
    ),
  ],
);

void main() {
  late GoRouter router;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    router = _router();
  });

  /// The table filtered to one name.
  Future<void> filtered(WidgetTester tester) async {
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router, size: const Size(1200, 800));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('records-filter')),
      'bru',
    );
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsNothing);
  }

  testWidgets('another entry of the menu clears the filter', (tester) async {
    await filtered(tester);
    router.go('/other');
    await tester.pumpAndSettle();
    expect(find.text('other'), findsOneWidget);
    router.go('/names');
    await tester.pumpAndSettle();
    for (final name in ['Ada', 'Bruno', 'Chiara']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('bru'), findsNothing);
  });

  testWidgets('opening a row and coming back keeps the filter', (tester) async {
    await filtered(tester);
    await tester.tap(find.text('Bruno'));
    await tester.pumpAndSettle();
    expect(find.text('page Bruno'), findsOneWidget);
    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('bru'), findsOneWidget);
    expect(find.text('Ada'), findsNothing);
  });
}
