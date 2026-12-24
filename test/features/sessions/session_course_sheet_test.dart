// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet that books a course whole: what it says before the button, the amount it sends, and what it does with a refusal,
// a full date, a request, a free course, dates paid before and an answer that never came.
import 'dart:io' show SocketException;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/domain/class_offer.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_courses.dart';
import 'package:deskilo/features/sessions/domain/session_join_requests.dart';
import 'package:deskilo/features/sessions/presentation/session_booking_act.dart';
import 'package:deskilo/features/sessions/presentation/session_course_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'course_screen_kit.dart';

const _booked = CourseBooked(enrolmentId: 'e1', sessions: 6, currency: 'GBP');
final _submit = find.byKey(const ValueKey('course-submit'));

/// Keeps the requests sent; nothing else is asked of it here.
class _Requests implements SessionJoinRequestPort {
  final List<({String? course, String? session, String member})> sent = [];

  @override
  Future<JoinRequestAnswer> send(
    String workspaceId, {
    required String requestId,
    String? sessionId,
    String? courseSeriesId,
    required String memberId,
    String? message,
  }) async {
    sent.add((course: courseSeriesId, session: sessionId, member: memberId));
    return const JoinRequestAnswer(
      joinRequestId: 'r1',
      state: JoinRequestState.requested,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Opens the sheet over [port] for the member m1.
Future<_Requests> _open(
  WidgetTester tester,
  FakeCourses port, {
  Size size = const Size(390, 844),
  double textScale = 1,
  String? client,
}) async {
  final requests = _Requests();
  await pumpCourseScreen(
    tester,
    port,
    Builder(
      builder: (context) => TextButton(
        onPressed: () => showCourseSheet(
          context,
          workspaceId: 'ws-1',
          courseSeriesId: 'c1',
          memberId: 'm1',
          client: client,
        ),
        child: const Text('open'),
      ),
    ),
    size: size,
    textScale: textScale,
    requests: requests,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return requests;
}

/// Presses the button of the sheet.
Future<void> _press(WidgetTester tester) async {
  await tester.tap(_submit);
  await tester.pumpAndSettle();
}

/// A refusal with the reason and the facts of [details].
PostgrestException _refusal(String details) => PostgrestException(
  message: 'refused',
  code: DkCode.dko08,
  details: details,
);

void main() {
  test('a session of a course is booked or asked for with its course; what the person holds in it comes first', () {
    final session = BookableSession(
      id: 'd0',
      serviceName: 'Breathwork',
      startsAt: courseStart,
      endsAt: courseStart.add(const Duration(hours: 1)),
      capacity: 8,
      courseSeriesId: 'c1',
    );
    const mine = MySessionBooking(
      id: 'b1',
      sessionId: 'd0',
      state: SessionBookingState.booked,
    );
    expect(SessionActKind.of(ClassOffer(session)), SessionActKind.bookCourse);
    expect(
      SessionActKind.of(ClassOffer(session, onRequest: true)),
      SessionActKind.askCourse,
    );
    expect(SessionActKind.of(ClassOffer(session, mine: mine)), SessionActKind.cancel);
  });

  testWidgets(
    'it says the price, the deadline and every date, and sends the amount shown',
    (tester) async {
      final port = FakeCourses(testCourse(), [_booked]);
      await _open(tester, port);
      expect(find.text('Breathwork: six evenings'), findsOneWidget);
      expect(textAt(tester, 'course-price'), 'Price of the course: £90.00');
      expect(textAt(tester, 'course-count'), '6 dates to come');
      expect(
        textAt(tester, 'course-owed-note'),
        contains('settled at the desk'),
      );
      expect(textAt(tester, 'course-deadline'), contains('nothing is owed'));
      expect(find.byKey(const ValueKey('course-date-d0')), findsOneWidget);
      expect(find.text('Book the course: £90.00'), findsOneWidget);
      await _press(tester);
      expect(port.booked.single.minor, 9000);
      expect(port.booked.single.member, 'm1');
      expect(_submit, findsNothing);
      expect(find.text('The course is booked.'), findsOneWidget);
    },
  );

  testWidgets(
    'a price changed since: the refusal, the new price in the open sheet, and the next press agrees to it',
    (tester) async {
      final port = FakeCourses(testCourse(), [
        _refusal(
          '{"reason": "price_changed", "price_minor": 9500, "currency": "GBP"}',
        ),
        _booked,
      ]);
      await _open(tester, port);
      port.course = testCourse(price: 9500);
      await _press(tester);
      expect(
        find.textContaining('This course costs £95.00 now'),
        findsOneWidget,
      );
      expect(find.text('Book the course: £95.00'), findsOneWidget);
      await _press(tester);
      expect(port.booked.map((b) => b.minor), [9000, 9500]);
      expect(port.booked.first.id, isNot(port.booked.last.id));
    },
  );

  testWidgets('a full date is named and there is no button', (tester) async {
    await _open(tester, FakeCourses(testCourse(fullAt: courseStart)));
    expect(find.byKey(const ValueKey('course-full')), findsOneWidget);
    expect(
      find.textContaining(
        'is full. A course is booked when every date has a place.',
      ),
      findsOneWidget,
    );
    expect(_submit, findsNothing);
  });

  testWidgets(
    'joined on request: it asks for the whole course and books nothing',
    (tester) async {
      final port = FakeCourses(testCourse(join: SessionJoinMode.request));
      final requests = await _open(tester, port);
      expect(find.text('Ask for the course'), findsOneWidget);
      await _press(tester);
      expect(requests.sent.single, (course: 'c1', session: null, member: 'm1'));
      expect(port.booked, isEmpty);
      expect(_submit, findsNothing);
    },
  );

  testWidgets('for a client it is booked, also where it is joined on request', (
    tester,
  ) async {
    final port = FakeCourses(testCourse(join: SessionJoinMode.request), [
      _booked,
    ]);
    final requests = await _open(tester, port, client: 'Priya Nair');
    expect(textAt(tester, 'course-for'), 'For Priya Nair');
    await _press(tester);
    expect(port.booked.single.member, 'm1');
    expect(requests.sent, isEmpty);
  });

  testWidgets('a course that costs nothing says so and names no debt', (
    tester,
  ) async {
    final port = FakeCourses(testCourse(price: 0), [_booked]);
    await _open(tester, port);
    expect(textAt(tester, 'course-free'), 'This course costs nothing.');
    expect(find.byKey(const ValueKey('course-owed-note')), findsNothing);
    expect(find.text('Book the course'), findsOneWidget);
    await _press(tester);
    expect(port.booked.single.minor, 0);
  });

  testWidgets('what was paid for single dates is taken off before the button', (
    tester,
  ) async {
    final port = FakeCourses(testCourse(deduct: 1500), [_booked]);
    await _open(tester, port);
    expect(
      textAt(tester, 'course-deducted'),
      'Paid already for single dates: £15.00',
    );
    expect(textAt(tester, 'course-owed'), 'Then owed: £75.00');
    expect(find.text('Book the course: £75.00'), findsOneWidget);
    await _press(tester);
    expect(
      port.booked.single.minor,
      9000,
      reason: 'the price of the course is agreed',
    );
  });

  testWidgets(
    'a lost answer keeps the sheet; pressing again sends the same request',
    (tester) async {
      final port = FakeCourses(testCourse(), [
        const SocketException('lost'),
        _booked,
      ]);
      await _open(tester, port);
      await _press(tester);
      expect(find.textContaining('The answer did not arrive'), findsOneWidget);
      await _press(tester);
      expect(port.booked.map((b) => b.id).toSet(), hasLength(1));
      expect(_submit, findsNothing);
    },
  );

  testWidgets('a person who is in the course already is told so', (
    tester,
  ) async {
    const held = CourseEnrolment(id: 'e1', state: CourseEnrolmentState.active);
    await _open(tester, FakeCourses(testCourse(enrolment: held)));
    expect(find.byKey(const ValueKey('course-joined')), findsOneWidget);
    expect(_submit, findsNothing);
  });

  for (final width in const [390.0, 768.0, 1440.0]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets(
        '20 dates at ${width.toInt()} px and text scale $scale: the dates scroll, the button stays',
        (tester) async {
          final height = width == 390 ? 844.0 : 900.0;
          await _open(
            tester,
            FakeCourses(testCourse(count: 20, places: 2)),
            size: Size(width, height),
            textScale: scale,
          );
          expect(tester.takeException(), isNull);
          expect(_submit.hitTestable(), findsOneWidget);
          await tester.ensureVisible(
            find.byKey(const ValueKey('course-date-d19')),
          );
          await tester.pumpAndSettle();
          expect(_submit.hitTestable(), findsOneWidget);
          expect(
            tester
                .getRect(find.byKey(const ValueKey('course-date-d19')))
                .bottom,
            lessThanOrEqualTo(tester.getRect(_submit).top),
          );
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
