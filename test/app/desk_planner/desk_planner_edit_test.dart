// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3636 (studio S7) -- editing the week in the Demo: a class dragged to Wednesday and the same class moved by its form make
// the same change of the draft; Publish moves the class and closes the draft; N opens the form of a new class; a change
// planned on an entry that changed since is refused with its position, nothing applied, and taken out from the dialog;
// a publication that touches the Demo's booked Thursday names it after Publish, kept as it was (1131). #3636 (1167) -- the
// booked Thursday asks its question, in its date form and under its change in the draft; cancel is kept on the change
// and the publication names the class called off for its people.
import 'package:deskilo/app/desk_planner/desk_planner_draft.dart';
import 'package:deskilo/app/desk_planner/desk_planner_page.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/providers/session_plan_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/desk_calendar.dart';

const _ws = 'ws-1';
const _tuesday = 'demo-timetable-yoga-tuesday';
const _thursday = 'demo-timetable-yoga-thursday';

/// The Monday a week after the Demo's "now", and the Tuesday and Wednesday of that week.
DateTime _monday() {
  final d = DateTime.parse(demoToday()).add(const Duration(days: 7));
  return DateTime(d.year, d.month, d.day - (d.weekday - 1));
}

String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime _tue() => _monday().add(const Duration(days: 1));
DateTime _wed() => _monday().add(const Duration(days: 2));
DateTime _thu() => _monday().add(const Duration(days: 3));
DateTime _fri() => _monday().add(const Duration(days: 4));

Finder _block(String entry, DateTime on) => find.byKey(ValueKey('planner-session-$entry@${_iso(on)}'));
Finder _dayHeader(DateTime d) => find.byKey(ValueKey('planner-day-${d.year}-${d.month}-${d.day}'));

ProviderContainer _scope(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DeskPlannerPage)));

Future<SessionChangeSet?> _draft(WidgetTester tester) => _scope(tester).read(sessionChangeSetPortProvider).draft(_ws);

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> _open(WidgetTester tester) async {
  await pumpDeskCalendar(tester, size: const Size(1440, 1000), query: '?board=sessions&day=${_iso(_monday())}');
  await _settle(tester);
  expect(_block(_tuesday, _tue()), findsOneWidget);
}

/// The Tuesday class dragged to Wednesday, its column and its hour kept.
Future<void> _dragToWednesday(WidgetTester tester) async {
  final dx = tester.getTopLeft(_dayHeader(_wed())).dx - tester.getTopLeft(_dayHeader(_tue())).dx;
  await tester.drag(_block(_tuesday, _tue()), Offset(dx, 0));
  await _settle(tester);
}

void main() {
  testWidgets('a drag and the form make the same change; Publish moves the class', (tester) async {
    await _open(tester);
    await _dragToWednesday(tester);
    final dragged = (await _draft(tester))!.changes.single;
    expect(dragged, isA<DatePlanned>());
    expect(find.byKey(const ValueKey('planner-change-0')), findsOneWidget);
    expect(_block(_tuesday, _tue()), findsOneWidget, reason: 'a draft changes nothing yet');

    await tester.tap(find.byKey(const ValueKey('planner-discard')));
    await _settle(tester);
    expect((await _draft(tester))!.changes, isEmpty);

    await tester.tap(_block(_tuesday, _tue()));
    await _settle(tester);
    await tester.tap(find.byKey(ValueKey('planner-session-day-${_wed().day}')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('planner-session-add')));
    await _settle(tester);
    final formed = (await _draft(tester))!.changes.single;
    expect(formed.toItem(), dragged.toItem(), reason: 'the drag and the form make one command');

    await tester.tap(find.byKey(deskPlannerPublishKey));
    await _settle(tester);
    expect(await _draft(tester), isNull, reason: 'the published draft is closed');
    final entries = await _scope(tester).read(sessionTimetableRepositoryProvider).entries(_ws);
    expect(entries.firstWhere((e) => e.id == _tuesday).revision, 2);
    expect(
      tester.getTopLeft(_block(_tuesday, _tue())).dx,
      greaterThanOrEqualTo(tester.getTopLeft(_dayHeader(_wed())).dx),
      reason: 'the class of Tuesday now runs on Wednesday',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('N opens the form of a new class', (tester) async {
    await _open(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await _settle(tester);
    expect(find.byKey(const ValueKey('planner-entry-add')), findsOneWidget);
  });

  testWidgets('a change planned on an entry changed since is refused with its position, and taken out', (tester) async {
    await _open(tester);
    await _dragToWednesday(tester);
    // the entry changes behind the draft
    final repository = _scope(tester).read(sessionTimetableRepositoryProvider);
    final entry = (await repository.entries(_ws)).firstWhere((e) => e.id == _tuesday);
    await repository.saveEntry(_ws, entry.draft, id: entry.id, expectedRevision: entry.revision);

    await tester.tap(find.byKey(deskPlannerPublishKey));
    await _settle(tester);
    expect(find.byKey(const ValueKey('planner-conflict')), findsOneWidget);
    expect(find.textContaining('Change 1:'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('planner-conflict-remove')));
    await _settle(tester);
    expect((await _draft(tester))!.changes, isEmpty, reason: 'the refused change is taken out');
    expect(_block(_tuesday, _tue()), findsOneWidget);
    expect(
      tester.getTopLeft(_block(_tuesday, _tue())).dx,
      lessThan(tester.getTopLeft(_dayHeader(_wed())).dx),
      reason: 'nothing was applied',
    );
  });

  testWidgets('a short way asks for a reason: back changes nothing, a reason goes on and stays with the change', (tester) async {
    await _open(tester);
    await _dragToWednesday(tester);
    final port = _scope(tester).read(sessionChangeSetPortProvider) as InMemorySessionChangeSets;
    final asked = <DatePlanned>[];
    port.shortWay = (change) {
      asked.add(change);
      return true;
    };
    await tester.tap(find.byKey(deskPlannerPublishKey));
    await _settle(tester);
    expect(find.byKey(const ValueKey('planner-travel-short')), findsOneWidget);
    expect(find.byKey(const ValueKey('planner-conflict')), findsNothing);
    final goOn = find.byKey(const ValueKey('planner-travel-go-on'));
    expect(tester.widget<FilledButton>(goOn).onPressed, isNull, reason: 'a reason is needed');
    await tester.tap(find.byKey(const ValueKey('planner-travel-back')));
    await _settle(tester);
    expect((await _draft(tester))!.changes, hasLength(1), reason: 'the draft waits as it was');

    await tester.tap(find.byKey(deskPlannerPublishKey));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('planner-travel-reason')), 'She comes by bicycle');
    await _settle(tester);
    port.shortWay = (change) {
      asked.add(change);
      return change.travelReason == null;
    };
    await tester.tap(goOn);
    await _settle(tester);
    expect(await _draft(tester), isNull, reason: 'published');
    expect(asked, hasLength(2), reason: 'with its reason the change is asked nothing');
    final sent = asked.last.withTravelReason('She comes by bicycle');
    expect((sent.toItem()['change']! as Map)['travel_reason'], 'She comes by bicycle');
    expect((sent.withBooked(BookedAnswer.move) as DatePlanned).travelReason, 'She comes by bicycle');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a publication that touches a booked date names it after Publish, kept as it was', (tester) async {
    await _open(tester);
    expect(_block(_thursday, _thu()), findsOneWidget, reason: 'the Demo\'s booked Thursday');
    // the booked Thursday moved to Friday, as its date form plans it
    await _scope(tester).read(sessionPlanCommandsProvider).plan(
      _ws,
      DatePlanned(
        entryId: _thursday,
        expectedRevision: 1,
        recurrenceDate: _thu(),
        change: DateMoved(date: _fri(), startMinute: 18 * 60 + 30),
      ),
    );
    _scope(tester).invalidate(sessionPlanDraftProvider(_ws));
    await _settle(tester);
    expect((await _draft(tester))!.changes.single, isA<DatePlanned>());

    await tester.tap(find.byKey(deskPlannerPublishKey));
    await _settle(tester);
    expect(find.byKey(const ValueKey('planner-kept')), findsOneWidget);
    expect(find.byKey(ValueKey('planner-kept-$_thursday@${_iso(_thu())}')), findsOneWidget);
    expect(find.textContaining('18:30'), findsWidgets, reason: 'named at its old time');
    await tester.tap(find.byKey(const ValueKey('planner-kept-close')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('planner-kept')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a change to the booked date asks what becomes of its people; cancel is published and named', (tester) async {
    await _open(tester);
    // the 18:30 class lies below the first hours shown
    await tester.ensureVisible(_block(_thursday, _thu()));
    await _settle(tester);
    await tester.tap(_block(_thursday, _thu()));
    await _settle(tester);
    expect(find.byKey(const ValueKey('planner-session-booked')), findsNothing, reason: 'nothing changes for them yet');
    await tester.tap(find.byKey(ValueKey('planner-session-day-${_fri().day}')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('planner-session-booked')), findsOneWidget, reason: 'the date form asks too');
    expect(find.byKey(const ValueKey('planner-session-booked-move')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('planner-session-cancel')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('planner-session-cancel')));
    await tester.pump();
    expect(find.byKey(const ValueKey('planner-session-booked-move')), findsNothing, reason: 'a cancelled date never moves');
    await tester.tap(find.byKey(const ValueKey('planner-session-booked-cancel')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('planner-session-add')));
    await _settle(tester);
    expect((await _draft(tester))!.changes.single.booked, BookedAnswer.cancel, reason: 'the form keeps the answer');

    // the draft row asks the same question, and its answer is saved on the change
    expect(find.byKey(const ValueKey('planner-booked-0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('planner-booked-0-keep')));
    await _settle(tester);
    expect((await _draft(tester))!.changes.single.booked, BookedAnswer.keep);
    await tester.tap(find.byKey(const ValueKey('planner-booked-0-cancel')));
    await _settle(tester);
    expect((await _draft(tester))!.changes.single.booked, BookedAnswer.cancel);

    await tester.tap(find.byKey(deskPlannerPublishKey));
    await _settle(tester);
    expect(find.byKey(ValueKey('planner-called-off-$_thursday@${_iso(_thu())}')), findsOneWidget);
    expect(find.byKey(ValueKey('planner-kept-$_thursday@${_iso(_thu())}')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('planner-kept-close')));
    await _settle(tester);
    expect(tester.takeException(), isNull);
  });
}
