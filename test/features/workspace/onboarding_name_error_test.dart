// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creation of a business without a name: the error stands under the field, and what is typed next arrives in it,
// with and without a screen reader. The page takes the writing away when the button is pressed, so the field has to ask
// for it again; a field that already has the focus does not ask.
import 'package:deskilo/features/workspace/presentation/screens/onboarding_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/onboarding_flow.dart';

void main() {
  for (final reader in const [false, true]) {
    testWidgets('after the error the name can be typed, screen reader: $reader', (tester) async {
      final handle = reader ? tester.ensureSemantics() : null;
      await pumpApp(
        tester,
        const OnboardingScreen(),
        size: const Size(800, 1000),
        overrides: [...standardTestOverrides(), kindsOfServer],
      );
      await tester.pumpAndSettle();
      final field = find.descendant(
        of: find.byKey(const ValueKey('onboarding-name')),
        matching: find.byType(EditableText),
      );
      final node = tester.widget<EditableText>(field).focusNode;
      expect(node.hasFocus, isTrue);
      tester.testTextInput.log.clear();

      await tester.tap(find.byKey(const ValueKey('wizard-next')));
      await tester.pumpAndSettle();

      expect(find.text('Required'), findsOneWidget);
      expect(node.hasFocus, isTrue);
      expect(
        tester.testTextInput.log.map((call) => call.method),
        contains('TextInput.setClient'),
        reason: 'the field asks the page for the writing again',
      );
      tester.testTextInput.enterText('Atelier Lumen');
      await tester.pump();
      expect(find.text('Atelier Lumen'), findsOneWidget);
      handle?.dispose();
    });
  }
}
