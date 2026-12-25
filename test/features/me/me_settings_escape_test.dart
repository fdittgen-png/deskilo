// SPDX-License-Identifier: AGPL-3.0-or-later
//
// On a tablet each setting of Privacy and account comes from below, and Escape puts it away again.
import 'package:deskilo/core/ui/adaptive/task_surface.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'me_app.dart';

void main() {
  final settings = {
    'the photo': find.text('Photo'),
    'the number': find.text('WhatsApp'),
    'profession and bio': find.byKey(const ValueKey('visibility-about-edit')),
    'the language': find.text('Language'),
    'the theme': find.text('Theme'),
  };
  for (final MapEntry(key: name, value: setting) in settings.entries) {
    testWidgets('Escape puts away: $name', (tester) async {
      final router = await pumpMeApp(
        tester,
        workspace: FakeWorkspaceRepository.withWorkspace(),
        size: const Size(700, 900),
        extraOverrides: [personalShellEnabledProvider.overrideWithValue(true)],
      );
      await goTo(tester, router, '/me/account');
      await tester.ensureVisible(setting.first);
      await tester.pumpAndSettle();
      await tester.tap(setting.first);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(taskOnScreen, isFalse);
    });
  }
}
