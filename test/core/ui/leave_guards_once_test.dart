// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Leaving through LeaveGuards.leave asks once, also on an address whose exit
// asks by itself.
import 'package:deskilo/core/ui/unsaved_changes_guard.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/pump_app.dart';

/// A finder by the key of a button or a dialog.
Finder keyed(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('R12 a guarded page asks once, not a second time on its way out', (
    tester,
  ) async {
    late BuildContext page;
    var asked = 0;
    final router = GoRouter(
      initialLocation: '/form',
      routes: [
        GoRoute(
          path: '/form',
          onExit: (_, _) {
            asked++;
            return LeaveGuards.mayLeave();
          },
          builder: (_, _) => UnsavedChangesGuard(
            isDirty: () => true,
            child: Builder(
              builder: (context) {
                page = context;
                return const Scaffold(body: Text('form'));
              },
            ),
          ),
        ),
        GoRoute(path: '/next', builder: (_, _) => const Text('next')),
      ],
    );
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router);
    await tester.pumpAndSettle();
    LeaveGuards.leave(() => GoRouter.of(page).go('/next')).ignore();
    await tester.pumpAndSettle();
    await tester.tap(keyed('unsaved-changes-discard'));
    await tester.pumpAndSettle();
    expect(asked, 1);
    expect(keyed('unsaved-changes-dialog'), findsNothing);
    expect(find.text('next'), findsOneWidget);
  });
}
