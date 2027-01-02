// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the workspace code in a narrow window: no word breaks inside a button and every button is high enough for
// a finger, on a phone and in a browser window as narrow as one.
import 'package:deskilo/app/theme.dart';
import 'package:deskilo/core/ui/adaptive/touch_sizes.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_code_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/whole_words.dart';
import '../../ux/experience_guards.dart' show loadRealFonts;

void main() {
  setUpAll(loadRealFonts);

  for (final scale in const <double>[1, 1.3]) {
    testWidgets('buttons are whole and 44 px high at 390 px, text at $scale', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      workspace.myMember = workspace.myMember.copyWith(isOwner: true, isAdmin: true);
      await pumpApp(
        tester,
        const TouchSizes(child: WorkspaceCodeScreen()),
        size: const Size(390, 1600),
        locale: const Locale('fr'),
        textScale: scale,
        theme: DeskiloTheme.light(),
        overrides: standardTestOverrides(workspace: workspace),
      );
      await tester.pumpAndSettle();
      expect(brokenWords(tester, find.bySubtype<SegmentedButton<Object?>>()), isEmpty);
      final buttons = find.bySubtype<ButtonStyleButton>();
      expect(buttons, findsAtLeast(5));
      expect(brokenWords(tester, buttons), isEmpty);
      for (final button in buttons.evaluate()) {
        expect(button.size!.height, greaterThanOrEqualTo(44), reason: '${button.widget.key}');
      }
    }, variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.macOS}));
  }
}
