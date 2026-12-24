// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4069 — the Demo walked on a phone and at the desk: the directory's
// search finds Ada by part of her name, her page shows her next bookings
// and "All bookings (14 upcoming)", and that link opens the calendar filtered to her,
// which says so under its line of controls.
import 'package:deskilo/core/ui/kit/kit_metrics.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/demo_journeys.dart';
import '../helpers/screens/desk_calendar.dart' show goTo, locationOf;

const _ada = 'Ada Lindqvist';

Future<String> _toAdasBookings(WidgetTester tester, Size size) async {
  await pumpDemo(tester, openHub: false, size: size);
  await goTo(tester, '/directory');
  await tester.enterText(
    find.descendant(
      of: find.byKey(const ValueKey('directory-search')),
      matching: find.byType(TextField),
    ),
    'lindq',
  );
  await tester.pumpAndSettle();
  expect(find.text(_ada), findsOneWidget);
  expect(find.text('Bruno Kessler'), findsNothing);
  final names = ProviderScope.containerOf(tester.element(find.text(_ada)))
      .read(memberNamesProvider)
      .requireValue;
  final id = names.entries.firstWhere((e) => e.value == _ada).key;

  await goTo(tester, '/member/$id');
  final rows = find.byWidgetPredicate(
    (w) => '${w.key}'.contains('member-page-reservation-'),
  );
  expect(rows, findsNWidgets(KitMetrics.previewRows));
  final all = find.byKey(const ValueKey('member-page-all-bookings'));
  await tester.ensureVisible(all);
  await tester.pumpAndSettle();
  expect(
    find.descendant(of: all, matching: find.text('All bookings (14 upcoming)')),
    findsOneWidget,
  );
  await tester.tap(all);
  await tester.pumpAndSettle();
  expect(locationOf(tester), startsWith('/calendar'));
  return id;
}

void main() {
  for (final (where, size) in const [('on a phone', Size(390, 844)), ('at the desk', Size(1440, 900))]) {
    testWidgets('$where: search, her page, her bookings in the calendar', (tester) async {
      final id = await _toAdasBookings(tester, size);
      expect(locationOf(tester), contains('member=$id'));
      expect(
        find.descendant(of: find.byKey(const ValueKey('board-filter-member')), matching: find.textContaining(_ada)),
        findsOneWidget,
        reason: 'whose bookings these are',
      );
    });
  }
}
