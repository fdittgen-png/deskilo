// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The browser's Back leads to the page before: while the app asks its redirect again about the page the person is on, as
// it does each time a list or a right arrives, the history of the browser gets no second entry of that page, and where
// the answer leads on, the new page takes the place of the one that was left.
import 'package:deskilo/app/entry_resumption.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

void main() {
  testWidgets('a question asked again adds no page to the history of the browser', (tester) async {
    final history = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.navigation, (call) async {
      if (call.method != 'routeInformationUpdated') return null;
      final told = call.arguments as Map;
      if (told['replace'] == true && history.isNotEmpty) history.removeLast();
      history.add(told['uri'] as String);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.navigation, null));
    String? onward;
    final router = GoRouter(
      initialLocation: '/sign-in',
      redirect: (context, state) => state.uri.path == '/sign-in' ? onward : null,
      routes: [for (final path in ['/sign-in', '/plan', '/money']) GoRoute(path: path, builder: (_, _) => Text(path))],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    Future<void> again(int times) async {
      for (var i = 0; i < times; i++) {
        reaskRedirect(router);
        await tester.pumpAndSettle();
      }
    }

    await again(3);
    expect(history, ['/sign-in']);
    onward = '/plan';
    await again(2);
    expect(history, ['/plan']);
    router.go('/money');
    await tester.pumpAndSettle();
    await again(3);
    expect(history, ['/plan', '/money']);
  });
}
