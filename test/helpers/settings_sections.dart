// SPDX-License-Identifier: AGPL-3.0-or-later
// Navigate the settings scopes and disclosures through their visible headers.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'navigation.dart' show tapTab;

Future<void> openSettingsSection(WidgetTester tester, String id, {String pane = 'personal'}) async {
  // #4795 — at the desk every section is an open card of the page: opening
  // one is bringing it into view.
  final card = find.byKey(ValueKey('settings-$pane-section-$id'));
  if (card.evaluate().isNotEmpty) {
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    return;
  }
  final section = find.byKey(PageStorageKey('settings-section-$id'));
  final list = find.byKey(PageStorageKey('settings-$pane'));
  final scroll = find.descendant(of: list, matching: find.byType(Scrollable)).first;
  if (section.evaluate().isEmpty) await tester.scrollUntilVisible(section, 160, scrollable: scroll);
  final header = find.descendant(of: section, matching: find.byType(ListTile)).first;
  if (!ExpansibleController.of(tester.element(header)).isExpanded) {
    await tester.ensureVisible(header);
    await tester.pumpAndSettle();
    await tester.tap(header);
    await tester.pumpAndSettle();
  }
}

Future<void> showWorkspaceSettings(WidgetTester tester) async {
  if (find.byKey(const ValueKey('settings-workspace-tab')).evaluate().isEmpty) return;
  await tapTab(tester, 'settings-workspace-tab');
  await tester.pumpAndSettle();
  for (final id in ['workspace', 'administration', 'governance']) {
    final section = find.byKey(PageStorageKey('settings-section-$id'));
    if (section.evaluate().isEmpty) continue;
    await openSettingsSection(tester, id, pane: 'workspace');
  }
  // #4795 — at the desk the pane is a page of cards, not the phone's list.
  final scrolls = find.descendant(of: find.byKey(const PageStorageKey('settings-workspace')), matching: find.byType(Scrollable));
  if (scrolls.evaluate().isEmpty) return;
  tester.state<ScrollableState>(scrolls.first).position.jumpTo(0);
  await tester.pumpAndSettle();
}

/// #4795 — at the desk a settings page shows every section as a card:
/// [target] is brought into view. On a phone it does nothing. True when
/// [target] is shown.
Future<bool> revealInSettings(WidgetTester tester, Finder target) async {
  if (target.evaluate().isEmpty) return false;
  for (final pane in ['workspace', 'personal']) {
    final page = find.byKey(ValueKey('settings-$pane-sections'));
    if (page.evaluate().isEmpty) continue;
    final inPage = find.descendant(of: page, matching: target);
    if (inPage.evaluate().isEmpty) continue;
    await tester.ensureVisible(inPage.first);
    await tester.pumpAndSettle();
  }
  return true;
}
