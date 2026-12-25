// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The new Me between phone and desk: the dock is a rail of signs with one word each, and a finger hits each of them.
import 'package:deskilo/core/ui/me_kit/me_tokens.dart';
import 'package:deskilo/features/me/presentation/me_shell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/which_me.dart';
import 'me_app.dart';

void main() {
  testWidgets('every destination on the rail is a whole target, however short its word', (tester) async {
    final router = await pumpMeApp(tester, size: const Size(1024, 768), extraOverrides: [newMe()]);
    await goTo(tester, router, '/me');
    final rail = find.byKey(const ValueKey('me-rail'));
    expect(rail, findsOneWidget);
    for (final tab in MeTab.destinations) {
      final target = find.descendant(of: rail, matching: find.byKey(ValueKey(tab.destinationKey)));
      if (target.evaluate().isEmpty) continue; // hidden by the person
      final size = tester.getSize(target);
      // the width of the rail between its insets, whatever the word measures in the font at hand
      expect(size.width, MeLayout.dockCompactWidth - 2 * MeSpace.s2, reason: '${tab.name}: $size');
      expect(size.height, greaterThanOrEqualTo(MeLayout.minTarget), reason: '${tab.name}: $size');
    }
  });
}
