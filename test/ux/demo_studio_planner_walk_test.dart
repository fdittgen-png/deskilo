// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- the Demo walked through a week planned at the desk: the studio's owner opens next week, copies last
// week (the extra Tuesday class at 11:00 comes; the weekly classes, which come back by themselves, do not), moves the
// Tuesday class to Wednesday, and publishes. Until Publish nothing moves; after it the copy runs next Tuesday at 11:00,
// naming the class it was copied from, and the Tuesday class runs on Wednesday. Copying again brings nothing twice.
import 'package:deskilo/app/desk_planner/desk_planner_draft.dart';
import 'package:deskilo/app/desk_planner/desk_planner_page.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/screens/desk_calendar.dart';

const _ws = 'ws-1';
const _tuesday = 'demo-timetable-yoga-tuesday';
const _extra = 'demo-timetable-yoga-tuesday-extra';

/// The Monday of this week in the Demo, and the Monday after.
DateTime _thisMonday() {
  final d = DateTime.parse(demoToday());
  return DateTime(d.year, d.month, d.day - (d.weekday - 1));
}

DateTime _day(int offset) {
  final m = _thisMonday();
  return DateTime(m.year, m.month, m.day + offset);
}

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

Finder _block(String entry, DateTime on) => find.byKey(ValueKey('planner-session-$entry@${_iso(on)}'));
Finder _dayHeader(DateTime d) => find.byKey(ValueKey('planner-day-${d.year}-${d.month}-${d.day}'));

ProviderContainer _scope(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DeskPlannerPage)));

Future<SessionChangeSet?> _draft(WidgetTester tester) => _scope(tester).read(sessionChangeSetPortProvider).draft(_ws);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  testWidgets('next week: copy last week, move a class, publish', (tester) async {
    final nextTuesday = _day(8);
    final nextWednesday = _day(9);
    await pumpDeskCalendar(tester, size: const Size(1600, 1100), query: '?board=sessions&day=${_iso(_day(7))}');
    await _settle(tester);
    expect(_block(_tuesday, nextTuesday), findsOneWidget, reason: 'the weekly class is there by itself');

    // copy last week: only the classes of one date come, the extra Tuesday and those of today
    await tester.tap(find.byKey(const ValueKey('planner-copy-week')));
    await _settle(tester);
    final brought = (await _draft(tester))!.changes.cast<EntryPlanned>();
    expect(
      brought.map((c) => c.entry.copiedFrom!.entryId),
      everyElement(anyOf(_extra, startsWith('demo-timetable-today-'))),
      reason: 'the weekly classes come back by themselves',
    );
    final copied = brought.singleWhere((c) => c.entry.copiedFrom!.entryId == _extra);
    expect(copied.entry.copiedFrom, (entryId: _extra, date: _day(1)));
    expect(copied.entry.validFrom, nextTuesday);
    expect(find.textContaining('Copied: '), findsNWidgets(brought.length));

    // move the Tuesday class to Wednesday
    final dx = tester.getTopLeft(_dayHeader(nextWednesday)).dx - tester.getTopLeft(_dayHeader(nextTuesday)).dx;
    await tester.drag(_block(_tuesday, nextTuesday), Offset(dx, 0));
    await _settle(tester);
    expect((await _draft(tester))!.changes, hasLength(brought.length + 1));
    final entries = _scope(tester).read(sessionTimetableRepositoryProvider);
    expect(
      (await entries.entries(_ws)).where((e) => e.copiedFrom != null),
      isEmpty,
      reason: 'a draft changes nothing yet',
    );

    await tester.tap(find.byKey(deskPlannerPublishKey));
    await _settle(tester);
    expect(await _draft(tester), isNull, reason: 'the published draft is closed');
    final copy = (await entries.entries(_ws)).singleWhere((e) => e.copiedFrom?.entryId == _extra);
    expect((copy.validFrom, copy.validUntil, copy.startMinute), (nextTuesday, nextTuesday, 11 * 60));
    expect(_block(copy.id, nextTuesday), findsOneWidget, reason: 'the copy runs next Tuesday');
    expect(
      tester.getTopLeft(_block(_tuesday, nextTuesday)).dx,
      greaterThanOrEqualTo(tester.getTopLeft(_dayHeader(nextWednesday)).dx),
      reason: 'the Tuesday class runs on Wednesday',
    );

    // copying again brings nothing twice
    await tester.tap(find.byKey(const ValueKey('planner-copy-week')));
    await _settle(tester);
    expect(await _draft(tester), isNull);
    expect((await entries.entries(_ws)).where((e) => e.copiedFrom != null), hasLength(brought.length));
    expect(tester.takeException(), isNull);
  });
}
