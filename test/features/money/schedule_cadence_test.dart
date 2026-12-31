// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5217 -- a recurring expense's interval and count are read exactly: "3x", "2.5", zero, a negative, an overflow
// or a separator are refused with their reason under their field and nothing is sent; an intentional blank count
// repeats until the end; the command refuses an out-of-bounds cadence whatever its caller; the first due dates are
// spaced as the server spaces them.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/schedule_expense.dart';
import 'package:deskilo/features/money/domain/expense_schedule.dart';
import 'package:deskilo/features/money/domain/expense_schedule_draft.dart';
import 'package:deskilo/features/money/domain/schedule_cadence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/money_screen.dart' show pumpMoney;

Future<void> _openSheet(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.byKey(const ValueKey('scheduled-expenses-button')),
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.byKey(const ValueKey('scheduled-expenses-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('schedule-new')));
  await tester.pumpAndSettle();
  await tester.enterText(find.byKey(const ValueKey('schedule-title')), 'Internet');
  await tester.enterText(find.byKey(const ValueKey('schedule-amount')), '39.99');
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('schedule-submit')));
  await tester.tap(find.byKey(const ValueKey('schedule-submit')));
  await tester.pumpAndSettle();
}

Finder _under(String field, String text) =>
    find.descendant(of: find.byKey(ValueKey(field)), matching: find.text(text));

void main() {
  group('the interval', () {
    test('a whole number from 1 to 365 is taken', () {
      expect(readScheduleEvery('1'), (value: 1, problem: null));
      expect(readScheduleEvery(' 12 '), (value: 12, problem: null));
      expect(readScheduleEvery('365'), (value: 365, problem: null));
      expect(readScheduleEvery('007'), (value: 7, problem: null));
    });
    test('blank, a fraction, a letter or a separator is never read as every period', () {
      expect(readScheduleEvery('').problem, CadenceProblem.missing);
      expect(readScheduleEvery('   ').problem, CadenceProblem.missing);
      for (final text in ['3x', '2.5', '2,5', '1.000', 'x3', '1e2', '--1']) {
        expect(readScheduleEvery(text), (value: null, problem: CadenceProblem.notWhole), reason: text);
      }
    });
    test('zero, a negative or an overflow is out of range, never wrapped', () {
      for (final text in ['0', '-1', '366', '99999999999999999999999']) {
        expect(readScheduleEvery(text), (value: null, problem: CadenceProblem.outOfRange), reason: text);
      }
    });
  });

  group('the count', () {
    test('blank on purpose repeats until the end; spaces between digits are grouping', () {
      expect(readScheduleRepeat(''), (value: null, problem: null));
      expect(readScheduleRepeat(' '), (value: null, problem: null));
      expect(readScheduleRepeat('1 2'), (value: 12, problem: null));
      expect(readScheduleRepeat('500'), (value: 500, problem: null));
    });
    test('a fraction is never "no limit", and an excess is never cut', () {
      expect(readScheduleRepeat('2.5').problem, CadenceProblem.notWhole);
      expect(readScheduleRepeat('2,5').problem, CadenceProblem.notWhole);
      expect(readScheduleRepeat('501').problem, CadenceProblem.outOfRange);
      expect(readScheduleRepeat('0').problem, CadenceProblem.outOfRange);
    });
  });

  test('the command refuses an out-of-bounds cadence and writes nothing', () async {
    final money = DemoMoney();
    final command = ExpenseSchedules(DemoExpenses(money));
    Future<ScheduleSent> schedule(int every, int? count) => command.schedule(
      'ws-1',
      ExpenseScheduleDraft(
        title: 'Internet',
        amountCents: 3999,
        startsOn: DateTime(2026, 1, 31),
        unit: ScheduleUnit.month,
        every: every,
        repeatCount: count,
      ),
      requestId: 'internet',
    );
    expect(await schedule(0, null), isA<ScheduleIncomplete>());
    expect(await schedule(366, null), isA<ScheduleIncomplete>());
    expect(await schedule(1, 0), isA<ScheduleIncomplete>());
    expect(await schedule(1, 501), isA<ScheduleIncomplete>());
    expect(money.createdSchedules, isEmpty);
    expect(await schedule(1, 3), isA<ScheduleRecorded>());
    expect(money.createdSchedules.single.repeatCount, 3);
  });

  test('the first due dates follow the server: a month end kept as close as each month allows', () {
    expect(
      scheduleFirstDates(startsOn: DateTime(2026, 1, 31), unit: ScheduleUnit.month, every: 1),
      [DateTime(2026, 1, 31), DateTime(2026, 2, 28), DateTime(2026, 3, 31)],
    );
    // the same cases as supabase/tests/database/1365_recurring_cost_dates.sql
    expect(
      scheduleFirstDates(startsOn: DateTime(2026, 1, 31), unit: ScheduleUnit.month, every: 1, count: 4).last,
      DateTime(2026, 4, 30),
    );
    expect(
      scheduleFirstDates(startsOn: DateTime(2024, 2, 29), unit: ScheduleUnit.year, every: 1, count: 5).last,
      DateTime(2028, 2, 29),
    );
    expect(
      [
        for (var k = 1; k < 4; k++)
          scheduleDueOn(anchor: DateTime(2026, 1, 31), unit: ScheduleUnit.month, every: 1, k: k),
      ],
      [DateTime(2026, 2, 28), DateTime(2026, 3, 31), DateTime(2026, 4, 30)],
      reason: 'a price that continues a series of the 31st falls on the 31st again',
    );
    final indexes = [
      for (final from in [
        DateTime(2025, 12),
        DateTime(2026, 1, 31),
        DateTime(2026, 2),
        DateTime(2026, 2, 28),
        DateTime(2026, 3),
        DateTime(2026, 3, 31),
        DateTime(2026, 4),
      ])
        scheduleIndexOn(anchor: DateTime(2026, 1, 31), unit: ScheduleUnit.month, every: 1, from: from),
    ];
    expect(indexes, [0, 0, 1, 1, 2, 2, 3]);
    expect(
      scheduleFirstDates(startsOn: DateTime(2026, 5, 13), unit: ScheduleUnit.week, every: 2, repeatCount: 2),
      [DateTime(2026, 5, 13), DateTime(2026, 5, 27)],
    );
    expect(
      scheduleFirstDates(
        startsOn: DateTime(2026, 5, 13),
        unit: ScheduleUnit.day,
        every: 10,
        endsOn: DateTime(2026, 5, 24),
      ),
      [DateTime(2026, 5, 13), DateTime(2026, 5, 23)],
    );
    expect(
      scheduleFirstDates(startsOn: DateTime(2024, 2, 29), unit: ScheduleUnit.year, every: 1, count: 2),
      [DateTime(2024, 2, 29), DateTime(2025, 2, 28)],
    );
  });

  for (final width in [360.0, 1366.0]) {
    testWidgets('at $width a malformed interval or count is refused under its field and nothing is sent', (
      tester,
    ) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final money = await pumpMoney(tester);
      await _openSheet(tester);

      await tester.enterText(find.byKey(const ValueKey('schedule-every')), '3x');
      await _submit(tester);
      expect(money.createdSchedules, isEmpty, reason: '"3x" is never every period');
      expect(_under('schedule-every', 'A whole number from 1 to 365.'), findsOneWidget);
      expect(find.byKey(const ValueKey('schedule-submit')), findsOneWidget, reason: 'the draft stays open');
      expect(find.byKey(const ValueKey('schedule-preview')), findsNothing);

      await tester.enterText(find.byKey(const ValueKey('schedule-every')), '3');
      await tester.enterText(find.byKey(const ValueKey('schedule-times')), '2.5');
      await tester.pump();
      expect(_under('schedule-every', 'A whole number from 1 to 365.'), findsNothing, reason: 'fixed, it is taken');
      await _submit(tester);
      expect(money.createdSchedules, isEmpty, reason: '"2.5" is never "no limit"');
      expect(
        _under('schedule-times', 'A whole number from 1 to 500, or empty to repeat until the end date.'),
        findsOneWidget,
      );

      await tester.enterText(find.byKey(const ValueKey('schedule-times')), '4');
      await tester.pump();
      expect(
        find.descendant(of: find.byKey(const ValueKey('schedule-preview')), matching: find.textContaining('Stops after 4 times')),
        findsOneWidget,
      );
      await tester.enterText(find.byKey(const ValueKey('schedule-times')), '');
      await tester.pump();
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('schedule-preview')),
          matching: find.textContaining('Repeats until it is ended'),
        ),
        findsOneWidget,
        reason: 'an intentional blank repeats until the end',
      );
      await _submit(tester);
      final created = money.createdSchedules.single;
      expect(created.every, 3);
      expect(created.repeatCount, isNull);
    });
  }
}
