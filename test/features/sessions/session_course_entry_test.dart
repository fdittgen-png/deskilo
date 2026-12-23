// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A course as one entry: what it says, and what "Cancel the course" asks and answers in time, late, once the course has
// begun, and for a course given up whose amount is still open.
import 'dart:io' show SocketException;

import 'package:deskilo/features/sessions/application/session_course_commands.dart';
import 'package:deskilo/features/sessions/domain/course_places.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/domain/session_courses.dart';
import 'package:deskilo/features/sessions/presentation/session_course_entry.dart';
import 'package:deskilo/features/sessions/presentation/session_course_words.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'course_screen_kit.dart';

/// The place of the person: [price] agreed, [open] of it owed, given up without owing it until [deadline].
CourseEnrolment _enrolment({
  CourseEnrolmentState state = CourseEnrolmentState.active,
  int price = 9000,
  int? open = 9000,
  PlacePaidBy? paidBy,
  required DateTime deadline,
}) => CourseEnrolment(
  id: 'e1',
  state: state,
  priceMinor: price,
  currency: 'GBP',
  openMinor: open,
  paidBy: paidBy,
  cancelDeadline: deadline,
);

final _inTime = kTestNow.add(const Duration(days: 5));
final _passed = kTestNow.subtract(const Duration(days: 1));

CourseCancelled _answer({int? open, bool late = false, bool credit = false}) =>
    CourseCancelled(
      enrolmentId: 'e1',
      state: CourseEnrolmentState.cancelled,
      currency: 'GBP',
      openMinor: open,
      late: late,
      creditOpen: credit,
    );

/// The entry of a course with [enrolment], whose cancellation is answered by [answers].
Future<(FakeCourses, List<bool>)> _pump(
  WidgetTester tester,
  CourseEnrolment enrolment, {
  List<Object> answers = const [],
  int count = 6,
  Size size = const Size(390, 844),
  double textScale = 1,
}) async {
  final port = FakeCourses(
    testCourse(count: count, enrolment: enrolment),
    answers,
  );
  final commands = SessionCourseCommands(port);
  final done = <bool>[];
  await pumpCourseScreen(
    tester,
    port,
    SingleChildScrollView(
      child: Builder(
        builder: (context) {
          final clock = CourseClock.of(context);
          final place = coursePlaces([port.course], (_) => true).single;
          return SessionCourseEntry(
            place: place,
            clock: clock,
            cancel: () => commands.cancel('ws-1', enrolmentId: enrolment.id),
            onCancelled: () => done.add(true),
            dates: [CourseDateLines(dates: place.dates, clock: clock)],
          );
        },
      ),
    ),
    size: size,
    textScale: textScale,
  );
  return (port, done);
}

/// Presses "Cancel the course", and answers what it says; confirms it.
Future<String> _cancel(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('course-cancel-c1')));
  await tester.pumpAndSettle();
  final question = textAt(tester, 'course-cancel-question')!;
  await tester.tap(find.byKey(const ValueKey('course-cancel-confirm')));
  await tester.pumpAndSettle();
  return question;
}

void main() {
  testWidgets(
    'one entry: title, next date, dates to come and what is open; its dates open',
    (tester) async {
      await _pump(tester, _enrolment(deadline: _inTime));
      expect(find.text('Breathwork: six evenings'), findsOneWidget);
      expect(textAt(tester, 'course-next-c1'), startsWith('Next: '));
      expect(textAt(tester, 'course-money-c1'), '£90.00 open');
      expect(find.byKey(const ValueKey('course-date-d0')), findsNothing);
      await tester.tap(find.text('6 dates to come'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('course-date-d5')), findsOneWidget);
    },
  );

  testWidgets('cancelled in time: nothing is owed, said before and after', (
    tester,
  ) async {
    final (port, done) = await _pump(
      tester,
      _enrolment(deadline: _inTime),
      answers: [_answer()],
    );
    expect(await _cancel(tester), contains('Nothing is owed for it.'));
    expect(port.cancelled.single.enrolment, 'e1');
    expect(
      find.text('The course is cancelled. Nothing is owed for it.'),
      findsOneWidget,
    );
    expect(done, [true]);
  });

  testWidgets('kept: nothing is sent', (tester) async {
    final (port, _) = await _pump(tester, _enrolment(deadline: _inTime));
    await tester.tap(find.byKey(const ValueKey('course-cancel-c1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('course-cancel-keep')));
    await tester.pumpAndSettle();
    expect(port.cancelled, isEmpty);
  });

  testWidgets(
    'late: the amount may stay owed; the answer frees it by the rule of the business',
    (tester) async {
      await _pump(
        tester,
        _enrolment(deadline: _passed),
        answers: [_answer(late: true)],
      );
      final question = await _cancel(tester);
      expect(question, contains('the amount of £90.00 may stay owed'));
      expect(question, isNot(contains('Nothing is owed')));
      expect(
        find.text('The course is cancelled. Nothing is owed for it.'),
        findsOneWidget,
      );
    },
  );

  testWidgets('begun: it says that the amount stays, and so does the answer', (
    tester,
  ) async {
    await _pump(
      tester,
      _enrolment(deadline: _passed),
      answers: [_answer(late: true, open: 9000)],
    );
    expect(
      await _cancel(tester),
      contains('Once the course has begun, it stays owed.'),
    );
    expect(
      find.textContaining('£90.00 stays open until it is settled'),
      findsOneWidget,
    );
  });

  testWidgets('paid: in time the business gives it back, late it stays there', (
    tester,
  ) async {
    const paid = PlacePaidBy(PlacePaidKind.invoice);
    await _pump(
      tester,
      _enrolment(open: null, paidBy: paid, deadline: _inTime),
      answers: [_answer(credit: true)],
    );
    expect(textAt(tester, 'course-money-c1'), 'Paid');
    await _cancel(tester);
    expect(
      find.textContaining('still has to give back what was paid'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await _pump(
      tester,
      _enrolment(open: null, paidBy: paid, deadline: _passed),
      answers: [_answer(late: true)],
    );
    expect(await _cancel(tester), contains('the £90.00 paid may stay with it'));
    expect(
      find.textContaining('What was paid stays with the business'),
      findsOneWidget,
    );
  });

  testWidgets(
    'given up but owed: it stays with its open amount and nothing to cancel',
    (tester) async {
      await _pump(
        tester,
        _enrolment(state: CourseEnrolmentState.cancelled, deadline: _passed),
      );
      expect(find.byKey(const ValueKey('course-given-up-c1')), findsOneWidget);
      expect(textAt(tester, 'course-money-c1'), '£90.00 open');
      expect(find.byKey(const ValueKey('course-cancel-c1')), findsNothing);
    },
  );

  testWidgets('a lost answer offers to send the same request again', (
    tester,
  ) async {
    final (port, done) = await _pump(
      tester,
      _enrolment(deadline: _inTime),
      answers: [const SocketException('lost'), _answer()],
    );
    await _cancel(tester);
    expect(done, isEmpty);
    await tester.tap(find.byKey(const ValueKey('course-cancel-again')));
    await tester.pumpAndSettle();
    expect(port.cancelled.map((c) => c.id).toSet(), hasLength(1));
    expect(done, [true]);
  });

  test(
    'settled and given up, or without a date to come and paid: no entry',
    () {
      for (final e in [
        _enrolment(
          state: CourseEnrolmentState.cancelled,
          open: null,
          deadline: _passed,
        ),
        _enrolment(open: null, deadline: _passed),
      ]) {
        expect(coursePlaces([testCourse(enrolment: e)], (_) => false), isEmpty);
      }
      expect(coursePlaces([testCourse()], (_) => true), isEmpty);
    },
  );

  for (final width in const [390.0, 768.0, 1440.0]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        '20 dates open at ${width.toInt()} px and text scale $scale',
        (tester) async {
          await _pump(
            tester,
            _enrolment(deadline: _inTime),
            count: 20,
            size: Size(width, 844),
            textScale: scale,
          );
          await tester.tap(find.text('20 dates to come'));
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(const ValueKey('course-date-d19')),
          );
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.byKey(const ValueKey('course-cancel-c1')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('course-cancel-c1')));
          await tester.pumpAndSettle();
          expect(
            find.byKey(const ValueKey('course-cancel-confirm')).hitTestable(),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
