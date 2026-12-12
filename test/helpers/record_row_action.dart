// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4795 slice 3 -- a row action of a records table, pressed as a person does at either width: on a phone the card's
// own button (keyed `<prefix>-<action>-<id>`), at the desk the row's menu ("More actions", then the action).
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs the action [action] of the row [id] of a master list keyed [prefix].
Future<void> tapRowAction(WidgetTester tester, String prefix, String action, String id) async {
  final card = find.byKey(ValueKey('$prefix-$action-$id'));
  if (card.evaluate().isNotEmpty) {
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pumpAndSettle();
    return;
  }
  final more = find.descendant(
    of: find.byKey(ValueKey('records-row-$id')),
    matching: find.byKey(const ValueKey('records-action-more')),
  );
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  await tester.tap(more);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey('records-action-$action')));
  await tester.pumpAndSettle();
}

/// Whether the row [id] offers [action] (its card's button, or its menu's entry at the desk).
Future<bool> rowOffers(WidgetTester tester, String prefix, String action, String id) async {
  if (find.byKey(ValueKey('$prefix-$action-$id')).evaluate().isNotEmpty) return true;
  final more = find.descendant(
    of: find.byKey(ValueKey('records-row-$id')),
    matching: find.byKey(const ValueKey('records-action-more')),
  );
  if (more.evaluate().isEmpty) return false;
  await tester.ensureVisible(more);
  await tester.pumpAndSettle();
  await tester.tap(more);
  await tester.pumpAndSettle();
  final offered = find.byKey(ValueKey('records-action-$action')).evaluate().isNotEmpty;
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
  return offered;
}
