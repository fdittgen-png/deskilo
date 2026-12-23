// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A course as the server answers it, what a refusal says of one, and the commands that book it and give it up: one request id
// per intent, kept after a lost answer.
import 'dart:async' show TimeoutException;
import 'dart:io' show SocketException;

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/feature_refusals.dart';
import 'package:deskilo/features/sessions/application/session_course_commands.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/domain/session_booking_refusal.dart';
import 'package:deskilo/features/sessions/domain/session_course_refusal.dart';
import 'package:deskilo/features/sessions/domain/session_courses.dart';
import 'package:deskilo/features/sessions/domain/session_join_requests.dart';
import 'package:deskilo/features/sessions/domain/session_refusal.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_roster_refusal.dart';
import 'package:deskilo/features/sessions/presentation/session_refusal_words.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Map<String, Object?> _course({
  Object? enrolment,
  Object? firstFullAt,
  int deduct = 0,
}) => {
  'course_series_id': 'c1',
  'title': 'Breathing in winter',
  'service_id': 's1',
  'occurrences': 6,
  'price_minor': 9000,
  'currency': 'GBP',
  'vat_percent': null,
  'join_mode': 'direct',
  'first_full_at': firstFullAt,
  'deduct_minor': deduct,
  'sessions': [
    {
      'session_id': 'd1',
      'starts_at': '2026-12-22T19:30:00+00:00',
      'ends_at': '2026-12-22T20:30:00+00:00',
      'places_left': 3,
    },
  ],
  'enrolment': enrolment,
};

const _enrolment = {
  'id': 'e1',
  'state': 'active',
  'price_minor': 7500,
  'currency': 'GBP',
  'open_minor': 7500,
  'paid_by': null,
  'cancel_deadline': '2026-12-21T19:30:00+00:00',
};

/// Answers each booking with what [answers] holds next; an exception is thrown.
class _Port implements SessionCoursePort {
  _Port(this.answers);

  final List<Object> answers;
  final List<({String id, int? minor})> sent = [];

  T _next<T>() => switch (answers.removeAt(0)) {
    final T answer => answer,
    final Exception error => throw error,
    final other => throw StateError('no answer: $other'),
  };

  @override
  Future<CourseBooked> book(
    String workspaceId, {
    required String requestId,
    required String courseSeriesId,
    required String memberId,
    required int agreedMinor,
  }) async {
    sent.add((id: requestId, minor: agreedMinor));
    return _next();
  }

  @override
  Future<CourseCancelled> cancel(
    String workspaceId, {
    required String requestId,
    required String enrolmentId,
  }) async {
    sent.add((id: requestId, minor: null));
    return _next();
  }

  @override
  Future<List<SessionCourse>> courses(
    String workspaceId, {
    String? memberId,
  }) async => const [];
}

void main() {
  group('a course as the server answers it', () {
    test(
      'a course nobody is in: its dates, its price and what is taken off',
      () {
        final c = SessionCourse.fromJson(_course(deduct: 1500));
        expect(c.title, 'Breathing in winter');
        expect(c.dates.single.placesLeft, 3);
        expect(c.dates.single.startsAt, DateTime.utc(2026, 12, 22, 19, 30));
        expect(c.join, SessionJoinMode.direct);
        expect(c.owedMinor, 7500, reason: 'a date paid already is taken off');
        expect(c.vatPercent, isNull);
        expect(c.joined, isFalse);
        expect(c.bookable, isTrue);
      },
    );

    test('a full date is in the way, and more taken off than it costs owes nothing', () {
      final c = SessionCourse.fromJson(
        _course(firstFullAt: '2026-12-29T19:30:00+00:00', deduct: 9900),
      );
      expect(c.bookable, isFalse);
      expect(c.firstFullAt, DateTime.utc(2026, 12, 29, 19, 30));
      expect(c.owedMinor, 0);
    });

    test('the place a person has, with what is open and until when it is given up in time', () {
      final e = SessionCourse.fromJson(_course(enrolment: _enrolment))
          .enrolment!;
      expect(e.active, isTrue);
      expect(e.openMinor, 7500);
      expect(e.lateAt(DateTime.utc(2026, 12, 21, 19)), isFalse);
      expect(e.lateAt(DateTime.utc(2026, 12, 21, 20)), isTrue);
    });

    test('a course given up and still owed may be booked again; an unknown state is no place', () {
      final gone = SessionCourse.fromJson(
        _course(enrolment: {..._enrolment, 'state': 'cancelled'}),
      );
      expect(gone.joined, isFalse);
      expect(gone.bookable, isTrue);
      expect(gone.enrolment!.openMinor, 7500);
      expect(CourseEnrolmentState.of('paused'), CourseEnrolmentState.other);
      expect(CourseEnrolmentState.of(null), CourseEnrolmentState.other);
    });

    test('an amount without its currency is no answer', () {
      expect(
        () => SessionCourse.fromJson({..._course(), 'currency': null}),
        throwsA(anything),
      );
    });

    test('the answers of a booking and of a cancellation', () {
      final booked = CourseBooked.fromJson(const {
        'enrolment_id': 'e1',
        'sessions': 6,
        'price_minor': 9000,
        'currency': 'GBP',
        'open_minor': 9000,
        'first_starts_at': '2026-12-22T19:30:00+00:00',
        'cancel_deadline': '2026-12-21T19:30:00+00:00',
        'replayed': false,
      });
      expect(
        (booked.sessions, booked.openMinor, booked.replayed),
        (6, 9000, false),
      );
      final gone = CourseCancelled.fromJson(const {
        'enrolment_id': 'e1',
        'state': 'cancelled',
        'late': true,
        'side': 'person',
        'sessions': 5,
        'open_minor': 9000,
        'currency': 'GBP',
        'credit_open': false,
        'replayed': true,
      });
      expect(
        (gone.late, gone.side, gone.sessions, gone.openMinor, gone.replayed),
        (true, 'person', 5, 9000, true),
      );
    });
  });

  test('a roster names the course a place belongs to, and the course given up that is still owed', () {
    final roster = SessionRoster.fromJson(const {
      'session_id': 'd1',
      'starts_at': '2026-12-22T19:30:00+00:00',
      'ends_at': '2026-12-22T20:30:00+00:00',
      'state': 'scheduled',
      'capacity': 8,
      'places': [
        {
          'booking_id': 'b1',
          'member_id': 'm1',
          'person': 'Ellie Hughes',
          'state': 'booked',
          'course': 'Breathing in winter',
          'open_minor': null,
          'currency': 'GBP',
          'pass_held': false,
          'paid_by': {'kind': 'invoice', 'number': 'SB-2', 'credited': false},
        },
        {
          'booking_id': 'b2',
          'member_id': 'm2',
          'person': 'Sam',
          'state': 'booked',
          'open_minor': 1800,
          'currency': 'GBP',
          'pass_held': true,
          'paid_by': null,
        },
      ],
      'course_owed': [
        {
          'booking_id': 'b3',
          'member_id': 'm3',
          'person': 'Priya Shah',
          'course': 'Breathing in winter',
          'open_minor': 9000,
          'currency': 'GBP',
          'paid_by': null,
          'pass_held': false,
        },
      ],
    });
    expect(roster.places.map((p) => p.payment!.course), [
      'Breathing in winter',
      null,
    ]);
    expect(roster.places.first.payment!.paidBy!.kind, PlacePaidKind.invoice);
    expect(roster.courseOwed.single.person, 'Priya Shah');
    expect(roster.courseOwed.single.payment.openMinor, 9000);
    expect(
      roster.withPlaces(const []).courseOwed,
      hasLength(1),
      reason: 'a place marked keeps it',
    );
  });

  group('a refusal about a course', () {
    final l10n = AppLocalizationsEn();
    setUpAll(registerSessionRefusals);

    test('names the course, the full date and the new price', () {
      const only =
          '{"reason": "course_only", "course": "Breathing in winter", "course_series_id": "c1"}';
      expect(
        SessionRefusal.of(DkCode.dko08, only).reason,
        SessionBookingRefusal.courseOnly,
      );
      expect(CourseRefusalFacts.of(only).courseSeriesId, 'c1');
      expect(
        FeatureRefusals.wordsFor(l10n, DkCode.dko08, only),
        'This session is booked with the course: Breathing in winter.',
      );

      final full = CourseRefusalFacts.of(
        '{"reason": "full", "starts_at": "2026-12-29T19:30:00+00:00"}',
      );
      expect(full.startsAt, DateTime.utc(2026, 12, 29, 19, 30));

      const price =
          '{"reason": "price_changed", "price_minor": 9500, "currency": "GBP"}';
      final now = CourseRefusalFacts.of(price);
      expect((now.priceMinor, now.currency), (9500, 'GBP'));
      expect(
        FeatureRefusals.wordsFor(l10n, DkCode.dko08, price),
        l10n.refusalCoursePriceChanged,
      );
      expect(
        FeatureRefusals.wordsFor(
          l10n,
          DkCode.dko08,
          '{"reason": "purchase_running"}',
        ),
        l10n.refusalCoursePurchaseRunning,
      );
    });

    test(
      'a detail that is a bare word, cut short or missing names nothing',
      () {
        for (final details in ['course_title', '{"reason": ', null, 7]) {
          expect(CourseRefusalFacts.of(details).course, isNull);
          expect(CourseRefusalFacts.of(details).startsAt, isNull);
        }
      },
    );

    test('the desk is told that no pass pays a course', () {
      const details =
          '{"reason": "course_no_pass", "course": "Breathing in winter"}';
      expect(
        SessionRosterRefusal.ofDetails(details),
        SessionRosterRefusal.courseNoPass,
      );
      expect(
        FeatureRefusals.wordsFor(l10n, DkCode.dko14, details),
        l10n.refusalCourseNoPass,
      );
    });

    test('every rule of a course on the timetable has its own words', () {
      final said = {
        for (final rule in [
          'course_malformed',
          'course_title',
          'course_occurrences',
          'course_price',
          'course_not_offered',
          'course_series_unknown',
          'course_occurrences_held',
          'course_series_required',
        ])
          FeatureRefusals.wordsFor(l10n, DkCode.dko01, rule),
      };
      expect(said, hasLength(8));
      expect(said, isNot(contains(l10n.refusalSessionRule)));
    });
  });

  group('the commands', () {
    final course = SessionCourse.fromJson(_course());
    const booked = CourseBooked(
      enrolmentId: 'e1',
      sessions: 6,
      currency: 'GBP',
      openMinor: 9000,
    );
    var made = 0;
    SessionCourseCommands on(_Port port) {
      made = 0;
      return SessionCourseCommands(port, newId: () => 'r${++made}');
    }

    test('a booking agrees to the price the person saw', () async {
      final port = _Port([booked]);
      final done = await on(port).book('ws', course: course, memberId: 'm1');
      expect((done as CourseDone<CourseBooked>).answer.enrolmentId, 'e1');
      expect(port.sent.single, (id: 'r1', minor: 9000));
    });

    test('a lost answer keeps its request id; an answer ends it', () async {
      final port = _Port([const SocketException('gone'), booked, booked]);
      final commands = on(port);
      expect(
        await commands.book('ws', course: course, memberId: 'm1'),
        isA<CourseLost<CourseBooked>>(),
      );
      await commands.book('ws', course: course, memberId: 'm1');
      await commands.book('ws', course: course, memberId: 'm1');
      expect(port.sent.map((s) => s.id), ['r1', 'r1', 'r2']);
    });

    test(
      'a refusal ends the intent, for a booking and for a cancellation',
      () async {
        const refused = PostgrestException(
          message: 'refused',
          code: DkCode.dko09,
          details: '{"reason": "unknown"}',
        );
        final port = _Port([refused, refused]);
        final commands = on(port);
        final first = await commands.cancel('ws', enrolmentId: 'e1');
        expect((first as CourseRefused<CourseCancelled>).error, refused);
        await commands.cancel('ws', enrolmentId: 'e1');
        expect(port.sent.map((s) => s.id), ['r1', 'r2']);
      },
    );

    test('what counts as lost may be given', () async {
      final port = _Port([TimeoutException('slow')]);
      final commands = SessionCourseCommands(
        port,
        isLost: (e) => e is TimeoutException,
      );
      expect(
        await commands.cancel('ws', enrolmentId: 'e1'),
        isA<CourseLost<CourseCancelled>>(),
      );
    });
  });
}
