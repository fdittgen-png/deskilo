// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3072 — the workspace configuration is ONE form with ONE Save: it asks
// before it is left with edits that were never saved, and only then. A step
// from a section back to the list of the sections is no leaving.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/workspace_settings_screen.dart'
    show pumpWorkspaceSettings;
import '../../helpers/workspace_settings_groups.dart';

const _save = Key('workspaceSettingsSave');
const _dialog = ValueKey('unsaved-changes-dialog');

/// Lets a section change, a dialog or a page move finish: fixed frames, as none of them runs longer.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Leaves the page as the system's back does: from a section to the list, from the list out of the page.
Future<void> _back(WidgetTester tester) async {
  if (find.byKey(const ValueKey('workspace-section-back')).evaluate().isNotEmpty) {
    await tester.binding.handlePopRoute();
    await _settle(tester);
  }
  await tester.binding.handlePopRoute();
  await _settle(tester);
}

Future<void> _typeInGroup(WidgetTester tester) async {
  await toggleWorkspaceSettingsGroup(tester, 'community');
  final field = find.byKey(const Key('workspaceSettingsInvitationTemplate'));
  await tester.ensureVisible(field);
  await _settle(tester);
  await tester.enterText(field, 'https://chat.whatsapp.com/AbcdEfgh1234');
  await tester.pump();
}

void main() {
  testWidgets('a clean configuration leaves without a question', (tester) async {
    await pumpWorkspaceSettings(tester);
    await _back(tester);
    expect(find.byKey(_dialog), findsNothing);
    expect(find.byKey(_save), findsNothing);
  });

  testWidgets('an edited configuration asks; Keep editing keeps the input, '
      'Discard leaves', (tester) async {
    await pumpWorkspaceSettings(tester, expand: false);
    await _typeInGroup(tester);
    await _back(tester);
    expect(find.byKey(_dialog), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-keep')));
    await _settle(tester);
    await openWorkspaceSettingsGroups(tester, ids: const ['community']);
    expect(find.text('https://chat.whatsapp.com/AbcdEfgh1234'), findsOneWidget);
    await _back(tester);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-discard')));
    await _settle(tester);
    expect(find.byKey(_save), findsNothing);
  });

  testWidgets('once saved, the configuration is clean again', (tester) async {
    await pumpWorkspaceSettings(tester, expand: false);
    await _typeInGroup(tester);
    await tester.tap(find.byKey(_save));
    await _settle(tester);
    await _back(tester);
    expect(find.byKey(_dialog), findsNothing);
    expect(find.byKey(_save), findsNothing);
  });

  testWidgets('from a section Back leads to the list, asks nothing and keeps '
      'what was typed; the list asks', (tester) async {
    await pumpWorkspaceSettings(tester,
        expand: false, size: const Size(390, 900));
    await _typeInGroup(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byKey(_dialog), findsNothing);
    expect(find.byKey(const ValueKey('workspace-sections')), findsOneWidget);
    expect(find.byKey(_save), findsOneWidget,
        reason: 'something is unsaved, so Save is there on the list too');
    await tester.tap(find.byKey(const ValueKey('workspace-section-community')));
    await _settle(tester);
    expect(find.text('https://chat.whatsapp.com/AbcdEfgh1234'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('workspace-section-back')));
    await _settle(tester);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect(find.byKey(_dialog), findsOneWidget);
  });
}
