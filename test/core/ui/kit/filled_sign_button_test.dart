// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A sign on a filled button is seen under each of the app's own themes, and only the kit draws such a button.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/theme/contrast.dart';
import 'package:deskilo/core/ui/kit/filled_sign_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lint/lint_sources.dart';

void main() {
  for (final (name, theme) in [
    ('light', DeskiloTheme.light()),
    ('dark', DeskiloTheme.dark()),
    ('warm', DeskiloTheme.warm()),
  ]) {
    testWidgets('its sign is seen in the $name theme', (tester) async {
      var pressed = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Center(
            child: FilledSignButton(icon: Icons.add, tooltip: 'New booking', onPressed: () => pressed++),
          ),
        ),
      );
      final sign = IconTheme.of(tester.element(find.byIcon(Icons.add))).color!;
      final fill = tester.widget<Material>(
        find.descendant(of: find.byType(FilledSignButton), matching: find.byType(Material)),
      );
      expect(Contrast.ratio(sign, fill.color!), greaterThanOrEqualTo(4.5));
      await tester.tap(find.byTooltip('New booking'));
      expect(pressed, 1);
    });
  }

  test('no page draws a filled icon button of its own: its sign would have the ink of the page', () {
    final own = scanLines(handWrittenDartFiles('lib'), (line) => line.contains('IconButton.filled('));
    expect(own, hasLength(1), reason: 'Use FilledSignButton of the kit: $own');
    expect(own.single, contains('filled_sign_button.dart'));
  });
}
