// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The card a page leads with is the primary colour and everything in it wears the colour that is read on it.
import 'package:deskilo/core/theme/personal_theme.dart';
import 'package:deskilo/core/ui/kit/kit_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (tokens, brightness) in [(PersonalTheme.light, Brightness.light), (PersonalTheme.dark, Brightness.dark)]) {
    testWidgets('the hero card is primary with onPrimary words and signs (${brightness.name})', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: personalThemeFrom(ThemeData(brightness: brightness, extensions: [tokens])),
          home: const Scaffold(
            body: KitCard(tone: KitCardTone.hero, child: Row(children: [Icon(Icons.wb_sunny_outlined), Text('Welcome')])),
          ),
        ),
      );
      final box = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(KitCard), matching: find.byType(DecoratedBox)).first,
      );
      expect((box.decoration as BoxDecoration).color, tokens.primary);
      expect(DefaultTextStyle.of(tester.element(find.text('Welcome'))).style.color, tokens.onPrimary);
      expect(IconTheme.of(tester.element(find.byType(Icon))).color, tokens.onPrimary);
    });
  }
}
