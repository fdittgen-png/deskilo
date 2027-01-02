// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Only a way out the person chose asks about unsaved work. Signing out and
// changing the business leave an open form without a question, and a question
// that is open by then is answered with leaving.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/session/task_context.dart';
import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:deskilo/core/ui/unsaved_changes_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';
import '../helpers/which_me.dart';

final _question = find.byKey(const ValueKey('unsaved-changes-dialog'));

/// The business the person is in, for a test that changes it.
class _Business extends Notifier<String> {
  @override
  String build() => 'first';

  /// Changes to [id].
  void to(String id) => state = id;
}

final _business = NotifierProvider<_Business, String>(_Business.new);

/// The signed-in app on the members' list, with a task over it in which something is typed.
Future<GoRouter> _typedOverMembers(WidgetTester tester, FakeAuthRepository auth) async {
  tester.view
    ..physicalSize = const Size(1440, 1000)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...standardTestOverrides(auth: auth, opensOnPlan: false), newMe()],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final router = GoRouter.of(tester.element(find.byType(Scaffold).first))..go('/members');
  await tester.pumpAndSettle();
  expect(router.state.uri.path, '/members');
  showTask<void>(
    tester.element(find.byType(Scaffold).last),
    size: TaskSize.beside,
    builder: (_) => const Material(child: TextField(key: ValueKey('typed'), autofocus: true)),
  ).ignore();
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('typed')), 'Atelier');
  await tester.pumpAndSettle();
  return router;
}

void main() {
  testWidgets('signing out leaves an open form for the sign-in page without a question', (tester) async {
    final auth = FakeAuthRepository.signedIn();
    await _typedOverMembers(tester, auth);
    await auth.signOut();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(_question, findsNothing);
    }
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('a question that is open when the person signs out closes, and the sign-in page opens', (tester) async {
    final auth = FakeAuthRepository.signedIn();
    final router = await _typedOverMembers(tester, auth);
    router.go('/settings');
    await tester.pumpAndSettle();
    expect(_question, findsOneWidget);
    await auth.signOut();
    await tester.pumpAndSettle();
    expect(_question, findsNothing);
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
  });

  testWidgets('a question that is open when the business changes is answered with leaving', (tester) async {
    late BuildContext page;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [taskContextTokenProvider.overrideWith((ref) => ref.watch(_business))],
        child: MaterialApp(
          home: Builder(
            builder: (context) {
              page = context;
              return const Scaffold();
            },
          ),
        ),
      ),
    );
    bool? leave;
    confirmDiscardChanges(page).then((answer) => leave = answer).ignore();
    await tester.pumpAndSettle();
    expect(_question, findsOneWidget);
    ProviderScope.containerOf(page).read(_business.notifier).to('second');
    await tester.pumpAndSettle();
    expect(_question, findsNothing);
    expect(leave, isTrue);
  });
}
