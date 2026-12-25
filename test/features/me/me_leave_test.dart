// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — leaving a space is an ordinary action on its card in Me:
// confirmed, then `leave_workspace`. Cancelling leaves nothing; an owner
// cannot leave the space ownerless, so the action is not offered.
//
// #2554 SPACE-04: the client half; the database refuses an owner's leave
// without a handover and lets a member leave, keeping the history
// (pgTAP 9999_owner_leave).
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/which_me.dart';
import 'me_app.dart';

Future<void> _openMenu(WidgetTester tester, String id) async {
  await tester.tap(find.byKey(ValueKey('space-menu-space:$id')));
  await tester.pumpAndSettle();
}

/// Lets the page's reads finish (bounded pumps, not a settle): an entry of the menu acts in the frame after the tap, and
/// the question it opens can be answered once what is still open there has been read.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 250));
  }
}

/// The way out of [id], in the options menu of its row.
Finder _leave(String id) => find.byKey(ValueKey('space-menu-space:$id-leave-$id'));

void main() {
  testWidgets('SPACE-04: leave a space from its card: confirmed, then left',
      (tester) async {
    final me = FakeMeRepository();
    final router = await pumpMeApp(tester, workspace: twoSpaces(), me: me, extraOverrides: [oldMe()]);
    await goTo(tester, router, '/me');

    await _openMenu(tester, 'ws-2');
    await tester.tap(_leave('ws-2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('me-leave-cancel')));
    await tester.pumpAndSettle();
    expect(me.left, isEmpty, reason: 'cancelling leaves nothing');

    await _openMenu(tester, 'ws-2');
    await tester.tap(_leave('ws-2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('me-leave-confirm')));
    await tester.pumpAndSettle();
    expect(me.left, ['ws-2']);
    expect(find.text('You left Second Space.'), findsOneWidget);
  });

  testWidgets('SPACE-04: an owner is not offered to leave',
      (tester) async {
    final me = FakeMeRepository();
    final router = await pumpMeApp(tester, workspace: twoSpaces(), me: me, extraOverrides: [oldMe()]);
    await goTo(tester, router, '/me');
    await _openMenu(tester, 'ws-1');
    final item = tester.widget<MenuItemButton>(_leave('ws-1'));
    expect(item.enabled, isFalse);
    expect(find.text('Owners hand the business over before leaving'), findsOneWidget);
    await tester.tap(_leave('ws-1'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('me-leave-confirm')), findsNothing);
    expect(me.left, isEmpty);
  });

  testWidgets('SPACE-04: a refused leave says so and changes nothing',
      (tester) async {
    final me = FakeMeRepository()..failure = Exception('server says no');
    final router = await pumpMeApp(tester, workspace: twoSpaces(), me: me, extraOverrides: [oldMe()]);
    await goTo(tester, router, '/me');
    await _openMenu(tester, 'ws-2');
    await tester.tap(_leave('ws-2'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('me-leave-confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Could not leave the place. Please try again.'), findsOneWidget);
    expect(find.byKey(const ValueKey('me-space-ws-2')), findsOneWidget);
  });

  testWidgets('leaving also refreshes the references My spaces and Home read '
      '(#3683)', (tester) async {
    var reads = 0;
    final me = FakeMeRepository();
    final router = await pumpMeApp(
      tester,
      workspace: twoSpaces(),
      me: me,
      extraOverrides: [
        oldMe(),
        personalWorkspaceRefsProvider.overrideWith((ref) async {
          reads++;
          return PersonalWorkspaceRefs.none;
        }),
      ],
    );
    await goTo(tester, router, '/me');
    final before = reads;
    expect(before, greaterThan(0), reason: 'the page reads them');
    await _openMenu(tester, 'ws-2');
    await tester.tap(_leave('ws-2'));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('me-leave-confirm')));
    await _settle(tester);
    expect(me.left, ['ws-2']);
    expect(reads, greaterThan(before), reason: 'read again after leaving');
  });
}
