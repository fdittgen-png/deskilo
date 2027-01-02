// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: a notice ends with the session it was raised in, on every page; whoever stays signed in keeps it.
import 'dart:async';

import 'package:deskilo/app/shell/snack_scope.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app's messenger with a notice that has an action, for whoever [session] says is signed in.
Future<void> _pumpWithNotice(WidgetTester tester, StreamController<String?> session) async {
  await tester.pumpWidget(ProviderScope(
    overrides: [sessionStateProvider.overrideWith((ref) => session.stream)],
    child: MaterialApp(
      builder: (context, child) => SignedOutNotices(child: child!),
      home: const Scaffold(body: Text('page')),
    ),
  ));
  session.add('u-1');
  await tester.pumpAndSettle();
  ScaffoldMessenger.of(tester.element(find.text('page'))).showSnackBar(SnackBar(
    content: const Text('Exported'),
    duration: const Duration(hours: 1),
    action: SnackBarAction(label: 'Download again', onPressed: () {}),
  ));
  await tester.pumpAndSettle();
  expect(find.text('Download again'), findsOneWidget);
}

void main() {
  for (final (words, next, left) in [
    ('signing out clears the notice and its action', null, 0),
    ('another account does not see it either', 'u-2', 0),
    ('the same person keeps it when the session is renewed', 'u-1', 1),
  ]) {
    testWidgets(words, (tester) async {
      final session = StreamController<String?>();
      addTearDown(session.close);
      await _pumpWithNotice(tester, session);
      session.add(next);
      await tester.pumpAndSettle();
      expect(find.text('Download again'), findsNWidgets(left));
      expect(find.text('Exported'), findsNWidgets(left));
    });
  }
}
