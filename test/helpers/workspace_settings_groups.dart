// SPDX-License-Identifier: AGPL-3.0-or-later
// Interaction helpers for the form's deliberate task disclosures.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> toggleWorkspaceSettingsGroup(WidgetTester tester, String id, {bool settle = true}) async {
  if (settle) await tester.pumpAndSettle();
  final group = find.byKey(ValueKey('workspace-group-$id'));
  final header = find.descendant(of: group, matching: find.byType(ListTile)).first;
  await tester.ensureVisible(header);
  if (settle) { await tester.pumpAndSettle(); } else { await tester.pump(kThemeAnimationDuration); }
  await tester.tap(header);
  await tester.pump();
  await tester.pump(kThemeAnimationDuration);
  if (settle) await tester.pumpAndSettle();
}

Future<void> openWorkspaceSettingsGroups(WidgetTester tester, {List<String> ids = const ['payments', 'community', 'appearance', 'membership', 'tools', 'danger']}) async {
  // #3619 — at the desk the sections are listed beside the one shown and
  // none is a card to open: the first asked for is shown.
  final desk = find.byKey(const ValueKey('workspace-sections'));
  if (desk.evaluate().isNotEmpty) {
    await tester.tap(find.byKey(ValueKey('workspace-section-${ids.first}')));
    await tester.pumpAndSettle();
    return;
  }
  for (final id in ids) {
    await toggleWorkspaceSettingsGroup(tester, id, settle: false);
  }
  await tester.ensureVisible(find.byKey(const Key('workspaceSettingsCountry')));
  await tester.pump(kThemeAnimationDuration);
}

/// Picks [country] (its English name) in the settings form's country
/// lookup. A country that does not offer a feature that is on asks first;
/// [confirm] answers it.
Future<void> pickWorkspaceCountry(
  WidgetTester tester,
  String country, {
  bool confirm = true,
}) async {
  final field = find.descendant(
    of: find.byKey(const Key('workspaceSettingsCountry')),
    matching: find.byType(EditableText),
  );
  await tester.ensureVisible(field);
  await tester.pumpAndSettle();
  await tester.tap(field);
  await tester.pump();
  await tester.enterText(field, country);
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('$country · ').last);
  await tester.pumpAndSettle();
  final dialog = find.byKey(
    Key(confirm ? 'country-change-confirm' : 'country-change-cancel'),
  );
  if (dialog.evaluate().isNotEmpty) {
    await tester.tap(dialog);
    await tester.pumpAndSettle();
  }
}
