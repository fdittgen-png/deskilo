// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The installation decides which Me it serves, and that decides the route table. Its answer comes after the first page is
// drawn, so the router can be built a second time under a person who is already somewhere: they stay there, or at the
// page of the other Me that holds the same thing.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/entry_intents.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/features/workspace/providers/instance_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/me/me_app.dart';

/// Opens the app with the installation's answer held back, goes to [asked] when given, lets it answer [personalShell] and
/// tells where the person stood before and after.
Future<({String before, String after})> _answeredLate(
  WidgetTester tester, {
  required bool personalShell,
  String? asked,
}) async {
  final answer = Completer<Map<String, bool>>();
  final first = await pumpMeApp(
    tester,
    opensOnPlan: false,
    extraOverrides: [installationFeaturesProvider.overrideWith((ref) => answer.future)],
  );
  if (asked != null) {
    first.go(asked);
    await tester.pumpAndSettle();
  }
  final before = first.state.uri.toString();
  answer.complete({'personalShell': personalShell});
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  expect(container.read(entryIntentsProvider), isNull, reason: 'nothing is kept to come back to');
  expect(tester.takeException(), isNull);
  return (before: before, after: container.read(routerProvider).state.uri.toString());
}

void main() {
  for (final (personalShell, name, messages) in [
    (true, 'the new Me', '/me/messages'),
    (false, 'the old Me', '/me?tab=messages'),
  ]) {
    testWidgets('the installation answers late with $name: who opened the messages is still there', (tester) async {
      final place = await _answeredLate(tester, personalShell: personalShell, asked: '/me?tab=messages');
      expect(place.after, messages);
    });

    testWidgets('the installation answers late with $name: a page of a business stays open', (tester) async {
      final place = await _answeredLate(tester, personalShell: personalShell, asked: '/members');
      expect(place, (before: '/members', after: '/members'));
    });

    testWidgets('the installation answers late with $name: who asked for no page stays where the app opened', (tester) async {
      final place = await _answeredLate(tester, personalShell: personalShell);
      expect(place.after, place.before);
    });
  }
}
