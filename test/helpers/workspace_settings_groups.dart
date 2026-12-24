// SPDX-License-Identifier: AGPL-3.0-or-later
// Interaction helpers for the sections of the settings form.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens section [id] from the list of the sections, or, where it has the page to itself, goes back to the list.
Future<void> toggleWorkspaceSettingsGroup(WidgetTester tester, String id, {bool settle = true}) async {
  if (settle) await tester.pumpAndSettle();
  final open = find.byKey(ValueKey('workspace-group-$id')).evaluate().isNotEmpty;
  final back = find.byKey(const ValueKey('workspace-section-back'));
  if (back.evaluate().isNotEmpty) {
    await tester.tap(back);
    await _pumpSection(tester);
    if (open) return;
  }
  final row = find.byKey(ValueKey('workspace-section-$id'));
  await tester.ensureVisible(row);
  await tester.tap(row);
  await _pumpSection(tester);
  if (settle) await tester.pumpAndSettle();
}

/// The frames the page needs to change its address and to show the section it names.
Future<void> _pumpSection(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(kThemeAnimationDuration);
  await tester.pump();
}

/// Shows the first section of [ids]: one section is shown at a time, at every width.
Future<void> openWorkspaceSettingsGroups(WidgetTester tester, {List<String> ids = const ['general']}) async {
  if (find.byKey(ValueKey('workspace-group-${ids.first}')).evaluate().isNotEmpty) return;
  await toggleWorkspaceSettingsGroup(tester, ids.first, settle: false);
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
