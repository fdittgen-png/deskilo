// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The window around the pages is drawn for the page shown. After the in-app
// Back it changes one frame later than the page, also when something inside it
// is built again in the frame between.
import 'package:deskilo/app/routed_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('a rebuild in the frame of Back keeps the window and the page argument', (tester) async {
    final tick = ValueNotifier(0);
    addTearDown(tick.dispose);
    final drawn = <String>[];
    final router = GoRouter(
      initialLocation: '/list',
      routes: [
        GoRoute(path: '/list', builder: (_, _) => const Text('list')),
        // Built from the object it was opened with, which no saved address holds.
        GoRoute(path: '/record', builder: (_, state) => Text((state.extra! as _Record).name)),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(
      routerConfig: router,
      builder: (context, child) => RoutedBuilder(
        router: router,
        builder: (context, path) => ValueListenableBuilder(
          valueListenable: tick,
          builder: (context, _, _) {
            drawn.add(path);
            // Another window for each page: the navigator below is mounted anew.
            return path == '/list' ? SizedBox(child: child) : Center(child: child);
          },
        ),
      ),
    ));
    router.push<void>('/record', extra: const _Record('Ada')).ignore();
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);
    expect(drawn.last, '/record');

    // The back arrow pops the navigator; the router hears of it only then.
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    tick.value++;
    await tester.pump();
    expect(drawn.last, '/record');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(drawn.last, '/list');
    expect(find.text('list'), findsOneWidget);
  });
}

class _Record {
  const _Record(this.name);

  final String name;
}
