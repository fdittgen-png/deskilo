// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server that is not connected says why inside the form, where the person's hand is: a notice of the page stood behind
// it on a phone.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../ux/me_reached_states.dart';
import '../../ux/me_screens.dart';

void main() {
  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()} the refusal stands in the form and can be read', (tester) async {
      final screen = meReachedScreens.singleWhere((s) => s.id == 'account · connect a server');
      await pumpMeScreen(tester, screen, screen.states['refused']!(), size: size);
      final said = find.text('This address or key is not a valid server.');
      expect(said.hitTestable(), findsOneWidget);
      expect(
        tester.getRect(find.byKey(const ValueKey('connection-dialog-save'))).overlaps(tester.getRect(said)),
        isFalse,
      );
    });
  }
}
