// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — My account lives in Me: the way back in the space's bar leads there, and "Privacy and account" in the menu of
// the person's avatar holds the rows that used to sit in Settings.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
/// From a page of a business to "Privacy and account" of the new Me.
Future<void> openMyAccount(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('shell-back-to-me')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('me-profile-settings')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('me-menu-account')));
  await tester.pumpAndSettle();
}

/// What scrolls the rows of the account; the page's row of chips scrolls too, so a test names which one it means.
Finder accountScrollable() =>
    find.descendant(of: find.byKey(const ValueKey('me-account-list')), matching: find.byType(Scrollable)).first;

/// Privacy & data, reached from Me since #1823 (it was a shield in the
/// space's bar).
Future<void> openMyPrivacy(WidgetTester tester) async {
  await openMyAccount(tester);
  final row = find.byKey(const ValueKey('me-privacy'));
  await tester.scrollUntilVisible(row, 200, scrollable: accountScrollable());
  await tester.pumpAndSettle();
  await tester.tap(row);
  await tester.pumpAndSettle();
}
