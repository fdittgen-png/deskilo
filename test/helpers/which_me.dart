// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which Me a test means. The person's own layer is drawn in one of two ways, and the installation decides which: the new
// pages with the dock, or the old shell of four tabs. A test that touches Me says which one it is about, so that it reads
// the same whatever an installation gets that never chose.

import 'package:deskilo/features/workspace/providers/instance_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// The installation switched the new Me off: the old shell with its four tabs at `/me?tab=`. For a test about that
/// shell, its cards or its addresses, and for nothing else.
Override oldMe() => _served(personalShell: false);

/// The installation serves the new Me: Today, Calendar, My places, Messages and Discover, the account behind the avatar.
/// For a test that goes through Me on its way somewhere, or that lands there.
Override newMe() => _served(personalShell: true);

/// What the installation answers, there from the first frame: the route table is built once, for the right Me.
Override _served({required bool personalShell}) =>
    installationFeaturesProvider.overrideWithValue(AsyncData({'personalShell': personalShell}));

/// From Today of the new Me to the creation of a business (`create`) or to joining one (`join`). A person without a
/// place finds both on the page; for whoever has one they stand behind the page's three dots.
Future<void> tapWayToAPlace(WidgetTester tester, String way) async {
  final button = find.byKey(ValueKey('me-home-$way'));
  if (button.evaluate().isEmpty) {
    await tester.tap(find.byKey(const ValueKey('me-overview-more')));
    await tester.pumpAndSettle();
  } else {
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
  }
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// The button on My places that opens the business [workspaceId]. Its key also names the installation, which a test of
/// one installation has no reason to know.
Finder placeButton(String workspaceId) => find.byWidgetPredicate((widget) {
  final key = widget.key;
  return key is ValueKey<String> && key.value.startsWith('my-space-open-') && key.value.endsWith(workspaceId);
}, description: 'the button that opens $workspaceId');

/// From any page of the new Me into the business [workspaceId], by its button on My places.
Future<void> enterFromMyPlaces(WidgetTester tester, String workspaceId) async {
  GoRouter.of(tester.element(find.byKey(const ValueKey('me-shell')))).go('/me/spaces');
  await tester.pumpAndSettle();
  await tester.ensureVisible(placeButton(workspaceId));
  await tester.pumpAndSettle();
  await tester.tap(placeButton(workspaceId));
  await tester.pumpAndSettle();
}

/// From any page of the new Me to the page where this installation's places are managed, by the entry behind the three
/// dots of My places.
Future<void> openPlacesToManage(WidgetTester tester) async {
  GoRouter.of(tester.element(find.byKey(const ValueKey('me-shell')))).go('/me/spaces');
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('my-spaces-more')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('my-spaces-manage')));
  await tester.pumpAndSettle();
}
