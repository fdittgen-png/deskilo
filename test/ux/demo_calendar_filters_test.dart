// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4021 — the Demo's reference business on a phone: the visitor opens the
// calendar, opens Filters and chooses two kinds. The line under the controls
// names them, and each is taken off there.
import 'package:deskilo/core/calendar/calendar_item.dart';
import 'package:deskilo/core/calendar/calendar_kind_labels.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/board_finders.dart';
import '../helpers/navigation.dart' show tapNavIcon;
import '../helpers/screens/demo_journeys.dart' show pumpDemo;

const _prefix = 'calendar-kind-';

void main() {
  testWidgets('two kinds chosen through Filters on a phone', (tester) async {
    final en = AppLocalizationsEn();
    await pumpDemo(tester, openHub: false, size: const Size(390, 844));
    await tapNavIcon(tester, Icons.calendar_month_outlined);
    await pressBoardTool(tester, 'filters');

    final offered = [
      for (final chip in tester.widgetList<FilterChip>(find.byType(FilterChip)))
        if (chip.key case ValueKey<String>(:final value) when value != '${_prefix}all') value,
    ];
    expect(offered.length, greaterThanOrEqualTo(2));
    final chosen = offered.take(2).toList();
    for (final key in chosen) {
      await tester.ensureVisible(find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('board-filters-close')));
    await tester.pumpAndSettle();

    for (final key in chosen) {
      final kind = CalendarKind.values.firstWhere((kind) => '$_prefix${kind.wire}' == key);
      expect(find.text(calendarKindLabel(en, kind)), findsOneWidget, reason: 'named under the controls');
    }
    await tester.tap(find.byIcon(Icons.clear).first);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.clear), findsOneWidget, reason: 'one is taken off, the other stays');
  });
}
