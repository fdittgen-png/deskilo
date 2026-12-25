// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A panel lies over one page of Me: Esc closes it at every width, also after the window was made narrow, and it goes when
// the page below changes by itself (a typed address, the browser's Back).
import 'package:deskilo/core/ui/me_kit/me_peek.dart';
import 'package:deskilo/core/ui/unsaved_changes_guard.dart';
import 'package:deskilo/features/me/presentation/me_personal_shell.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'me_app.dart';

const _desk = Size(1440, 900);
const _phone = Size(390, 844);

Finder _key(String key) => find.byKey(ValueKey(key));

/// Me at the desk on its places, with a panel over them; [typed]: with words in it that were not sent.
Future<GoRouter> _panelOverPlaces(WidgetTester tester, {bool typed = false}) async {
  final router = await pumpMeApp(
    tester,
    size: _desk,
    extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
  );
  await goTo(tester, router, '/me/spaces');
  final page = tester.element(find.byKey(const ValueKey('me-canvas')));
  MePeek.show<void>(
    page,
    builder: (_) => UnsavedChangesGuard(
      isDirty: () => typed,
      child: const MeSheet(title: 'A panel', child: TextField(key: ValueKey('panel-words'))),
    ),
  ).ignore();
  await tester.pumpAndSettle();
  expect(_key('me-peek'), findsOneWidget);
  return router;
}

/// The window is made as narrow as a phone.
Future<void> _narrow(WidgetTester tester) async {
  tester.view.physicalSize = _phone;
  await tester.pumpAndSettle();
}

Future<void> _esc(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Esc closes a panel after the window was made narrow', (tester) async {
    await _panelOverPlaces(tester);
    await _narrow(tester);
    expect(_key('me-peek'), findsOneWidget);
    await _esc(tester);
    expect(_key('me-peek'), findsNothing);
    expect(find.byType(MePersonalShell), findsOneWidget);
  });

  testWidgets('Esc still asks about the words typed in it', (tester) async {
    await _panelOverPlaces(tester, typed: true);
    await tester.tap(_key('panel-words'));
    await tester.pumpAndSettle();
    await _narrow(tester);
    await _esc(tester);
    expect(_key('me-peek'), findsOneWidget);
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('a panel closes when the page below it changes', (tester) async {
    final router = await _panelOverPlaces(tester);
    await goTo(tester, router, '/me/calendar');
    expect(_key('me-peek'), findsNothing);
    expect(router.state.uri.path, '/me/calendar');
  });

  testWidgets('a panel with words typed in it asks before it goes with its page', (tester) async {
    final router = await _panelOverPlaces(tester, typed: true);
    await goTo(tester, router, '/me/calendar');
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(_key('me-peek'), findsOneWidget);
  });

  testWidgets('what was opened from a panel goes with it', (tester) async {
    final router = await _panelOverPlaces(tester);
    MePeek.show<void>(
      tester.element(_key('panel-words')),
      builder: (_) => const MeSheet(title: 'A second panel', child: SizedBox()),
    ).ignore();
    await tester.pumpAndSettle();
    expect(find.text('A second panel'), findsOneWidget);
    await goTo(tester, router, '/me/calendar');
    expect(_key('me-peek'), findsNothing);
  });
}
