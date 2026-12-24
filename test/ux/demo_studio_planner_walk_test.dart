// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo walked through a week planned at the desk: the studio's owner opens next week, copies last week (the extra
// Tuesday class at 11:00 comes; the weekly classes, which come back by themselves, do not), carries the Tuesday class to
// Wednesday after the one copied there, and publishes. Until Publish nothing moves; after it the copy runs next Tuesday at 11:00, naming the class it
// was copied from, and the Tuesday class runs on Wednesday. Copying again brings nothing twice.
import 'package:deskilo/app/calendar/classes_calendar.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/board_finders.dart';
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

Finder _block(String entry, DateTime on) => boardItem('$entry@${_iso(on)}');

/// The number of [day] at the head of its column.
Finder _dayHeader(DateTime day) => find.text('${day.day}');

ProviderContainer _scope(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(ClassesCalendar)));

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
    await pumpDeskCalendar(
      tester,
      size: const Size(1600, 1100),
      query: '?board=sessions&view=week&day=${_iso(_day(7))}',
    );
    await _settle(tester);
    expect(_block(_tuesday, nextTuesday), findsOneWidget, reason: 'the weekly class is there by itself');

    // copy last week: only the classes of one date come, the extra Tuesday and those of today
    await pressBoardTool(tester, 'copy-week');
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
    await tester.tap(find.byKey(const ValueKey('planner-review')));
    await _settle(tester);
    expect(find.textContaining('Copied: '), findsNWidgets(brought.length), reason: 'the review names each');
    await tester.tap(find.byKey(const ValueKey('planner-review-close')));
    await _settle(tester);

    // move the Tuesday class to Wednesday, an hour and a half later: at its own hour the studio is taken by a copied class
    final block = _block(_tuesday, nextTuesday);
    final dx = tester.getCenter(_dayHeader(nextWednesday)).dx - tester.getCenter(_dayHeader(nextTuesday)).dx;
    await carry(tester, block, Offset(dx, 0));
    expect(find.byKey(const ValueKey('class-once')), findsNothing, reason: 'taken by the copied Yoga of 9:30');
    await carry(tester, block, Offset(dx, tester.getSize(block).height * 1.5));
    await tester.tap(find.byKey(const ValueKey('class-once')));
    await _settle(tester);
    expect((await _draft(tester))!.changes, hasLength(brought.length + 1));
    final entries = _scope(tester).read(sessionTimetableRepositoryProvider);
    expect(
      (await entries.entries(_ws)).where((e) => e.copiedFrom != null),
      isEmpty,
      reason: 'a draft changes nothing yet',
    );

    await tester.tap(find.byKey(const ValueKey('planner-publish')));
    await _settle(tester);
    expect(await _draft(tester), isNull, reason: 'the published draft is closed');
    final copy = (await entries.entries(_ws)).singleWhere((e) => e.copiedFrom?.entryId == _extra);
    expect((copy.validFrom, copy.validUntil, copy.startMinute), (nextTuesday, nextTuesday, 11 * 60));
    expect(_block(copy.id, nextTuesday), findsOneWidget, reason: 'the copy runs next Tuesday');
    expect(
      tester.getCenter(_block(_tuesday, nextTuesday)).dx,
      closeTo(tester.getCenter(_dayHeader(nextWednesday)).dx, dx / 2),
      reason: 'the Tuesday class runs on Wednesday',
    );

    // copying again brings nothing twice
    await pressBoardTool(tester, 'copy-week');
    await _settle(tester);
    expect(await _draft(tester), isNull);
    expect((await entries.entries(_ws)).where((e) => e.copiedFrom != null), hasLength(brought.length));
    expect(tester.takeException(), isNull);
  });
}
