// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton's course in the Demo, from the person who books it to the desk that settles it: booked whole it is owed
// once, 90.00, whatever the number of its evenings; one invoice settles it; the same request changes nothing; one evening
// of it is not booked alone; given up in time it costs nothing, late it stays owed, once; a full evening is named; the desk
// calls an evening off; a course put on the timetable is booked like it; and two starts of the Demo give the same totals.
import 'dart:convert' show jsonDecode;

import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_session_courses.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart';
import 'package:deskilo/core/demo/seed/demo_studio_course.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/workspace_calendar.dart'
    show workspaceLocationOf;
import 'package:deskilo/features/sessions/application/session_course_commands.dart';
import 'package:deskilo/features/sessions/data/in_memory_business_cancel.dart';
import 'package:deskilo/features/sessions/data/in_memory_open_places.dart';
import 'package:deskilo/features/sessions/data/in_memory_place_settlement.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/open_places.dart';
import 'package:deskilo/features/sessions/domain/roster_payment.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/domain/timetable_course.dart';
import 'package:deskilo/features/sessions/providers/open_places_providers.dart'
    show openPlacesPortProvider;
import 'package:deskilo/features/sessions/providers/place_settlement_providers.dart'
    show placeSettlementPortProvider;
import 'package:deskilo/features/sessions/providers/session_course_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart'
    show sessionTimetableRepositoryProvider;
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart'
    show sessionRosterPortProvider;
import 'package:deskilo/features/workspace/providers/workspace_providers.dart'
    show myMemberProvider;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_classes.dart';
import '../../helpers/screens/demo_studio.dart';

const _ws = demoStudioSpaceId;
const _visitor = 'brighton-visitor';

/// A refusal under [code] for [reason], with [facts] among its details.
Matcher _refused(
  String code,
  String reason, [
  Map<String, Object?> facts = const {},
]) => throwsA(
  isA<PostgrestException>().having((e) => e.code, 'code', code).having(
    (e) => jsonDecode('${e.details}'),
    'details',
    {'reason': reason, ...facts},
  ),
);

/// The studio as it starts on Monday 14 December 2026 at 8:00, asked by a visitor; the course starts a week later.
class _Studio {
  _Studio() {
    money
      ..services.add(demoBrightonCourse)
      ..standaloneInvoiceCommands.currency = 'GBP'
      ..standaloneInvoiceCommands.business =
          (DemoFixture.build()..revealStudio())
              .space(DemoSpaceKey.studio)
              .workspaces;
    seedStudioCourseInvoice(money, now);
    book = demoBookOf(money, () => now);
    courses = book.courses!..me = () => _visitor;
    roster = InMemorySessionRoster(
      sessions: const [],
      mine: const {},
      now: () => now,
    )..courses = courses;
  }

  DateTime now = DateTime.utc(2026, 12, 14, 8);
  late final DemoMoney money = DemoMoney(clock: () => now)..invoices.clear();
  late final DemoSessionBooking book;
  late final DemoSessionCourses courses;
  late final InMemorySessionRoster roster;

  /// The course as the visitor reads it.
  Future<SessionCourse> read() async => (await courses.courses(_ws)).single;

  Future<CourseBooked> join([String request = 'r-1']) => courses.book(
    _ws,
    requestId: request,
    courseSeriesId: demoStudioCourseSeriesId,
    memberId: _visitor,
    agreedMinor: demoStudioCoursePriceMinor,
  );

  Future<OpenPlaces> open() async =>
      (await InMemoryOpenPlaces(roster).open(_ws)).single;

  /// The visitor's bookings, as Me shows them, of the course alone.
  Future<List<MySessionBooking>> mine() async => [
    for (final b in await book.bookingsOf(_ws, _visitor))
      if (b.sessionId.startsWith(demoStudioCourseSeriesId)) b,
  ];

  /// The visitor's place on evening [n], from the first.
  Future<String> bookingOn(int n) async => (await mine())
      .singleWhere((b) => b.sessionId == '$demoStudioCourseSeriesId-$n')
      .id;

  List<Invoice> get invoices => [
    for (final i in money.invoices)
      if (i.memberId == _visitor) i,
  ];
}

void main() {
  late _Studio studio;
  setUp(() => studio = _Studio());

  test('the course is read with its six evenings and its price; one place is settled, one is owed', () async {
    final course = await studio.read();
    expect(
      (course.title, course.priceMinor, course.currency),
      (demoStudioCourseTitle, 9000, 'GBP'),
    );
    expect(course.dates.map((d) => d.startsAt), [
      for (final day in [21, 28]) DateTime.utc(2026, 12, day, 19),
      for (final day in [4, 11, 18, 25]) DateTime.utc(2027, 1, day, 19),
    ]);
    expect(course.dates.map((d) => d.placesLeft).toSet(), {6});
    expect(course.enrolment, isNull);
    final open = await studio.open();
    expect(
      (open.places, open.openMinor),
      (1, 9000),
      reason: 'Priya owes the course, Ellie has her invoice',
    );
    final evening = await studio.roster.roster(
      _ws,
      course.dates.last.sessionId,
    );
    expect(
      [
        for (final p in evening.places)
          (p.person, p.payment!.openMinor, p.payment!.paidBy?.number),
      ],
      [
        ('Ellie Hughes', null, demoStudioCourseInvoiceNumber),
        ('Priya Shah', 9000, null),
      ],
    );
  });

  test('booked whole it is owed once; the same request changes nothing; one invoice settles it', () async {
    final booked = await studio.join();
    expect(
      (booked.sessions, booked.openMinor, booked.cancelDeadline),
      (6, 9000, DateTime.utc(2026, 12, 21, 7)),
    );
    expect(await studio.mine(), hasLength(6));
    expect((await studio.open()).places, 2);
    expect((await studio.open()).openMinor, 18000);

    final again = await studio.join();
    expect((again.enrolmentId, again.replayed), (booked.enrolmentId, true));
    expect(await studio.mine(), hasLength(6));
    expect((await studio.open()).openMinor, 18000);
    await expectLater(
      studio.join('r-2'),
      _refused(DkCode.dko08, 'already_booked'),
    );

    final settle = InMemoryPlaceSettlement(studio.roster);
    final third = await studio.bookingOn(3);
    await expectLater(
      settle.settle(
        _ws,
        requestId: 's-0',
        bookingId: third,
        how: SettleHow.pass,
      ),
      _refused(DkCode.dko14, 'course_no_pass', {
        'course': demoStudioCourseTitle,
      }),
    );
    final paid = await settle.settle(
      _ws,
      requestId: 's-1',
      bookingId: third,
      how: SettleHow.invoice,
    );
    final same = await settle.settle(
      _ws,
      requestId: 's-2',
      bookingId: await studio.bookingOn(5),
      how: SettleHow.invoice,
    );
    expect(
      same.number,
      paid.number,
      reason: 'another evening of the course is the same course',
    );
    final invoice = studio.invoices.single;
    expect(
      (invoice.number, invoice.totalCents, invoice.currency),
      (paid.number, 9000, 'GBP'),
    );
    expect(invoice.lines.single.label, demoStudioCourseTitle);
    expect((await studio.open()).openMinor, 9000);
    expect((await studio.read()).enrolment!.openMinor, isNull);
  });

  test('one evening alone is refused with the course it belongs to; the desk may give it', () async {
    final first = (await studio.read()).dates.first.sessionId;
    Future<SessionBookingAnswer> alone() => studio.book.book(
      _ws,
      requestId: 'one',
      sessionId: first,
      memberId: _visitor,
    );
    await expectLater(
      alone(),
      _refused(DkCode.dko08, 'course_only', {
        'course': demoStudioCourseTitle,
        'course_series_id': demoStudioCourseSeriesId,
      }),
    );
    studio.book.booksForAnyone = () => true;
    expect((await alone()).state, SessionBookingState.booked);
    expect((await studio.read()).dates.first.placesLeft, 5);
    // the place they have already is part of the course they book then
    expect((await studio.join()).sessions, 6);
    expect(await studio.mine(), hasLength(6));
    expect((await studio.read()).dates.first.placesLeft, 5);
  });

  test(
    'another price than the one agreed is refused with the price of now',
    () async {
      await expectLater(
        studio.courses.book(
          _ws,
          requestId: 'r',
          courseSeriesId: demoStudioCourseSeriesId,
          memberId: _visitor,
          agreedMinor: 8000,
        ),
        _refused(DkCode.dko08, 'price_changed', {
          'price_minor': 9000,
          'currency': 'GBP',
        }),
      );
      expect(await studio.mine(), isEmpty);
    },
  );

  test('a full evening is named, and nothing is booked', () async {
    final third = (await studio.read()).dates[2];
    for (var n = 0; n < third.placesLeft; n++) {
      studio.roster.bookPlace(
        third.sessionId,
        bookingId: 'desk-$n',
        memberId: 'guest-$n',
        person: 'Guest $n',
      );
    }
    expect((await studio.read()).firstFullAt, third.startsAt);
    await expectLater(
      studio.join(),
      _refused(DkCode.dko08, 'full', {
        'starts_at': third.startsAt.toIso8601String(),
      }),
    );
    expect(await studio.mine(), isEmpty);
    expect((await studio.open()).openMinor, 9000);
  });

  test('given up before the deadline it costs nothing, and its invoice is credited', () async {
    final booked = await studio.join();
    await InMemoryPlaceSettlement(studio.roster).settle(
      _ws,
      requestId: 's',
      bookingId: await studio.bookingOn(1),
      how: SettleHow.invoice,
    );
    final gone = await studio.courses.cancel(
      _ws,
      requestId: 'c',
      enrolmentId: booked.enrolmentId,
    );
    expect(
      (gone.late, gone.side, gone.sessions, gone.openMinor, gone.creditOpen),
      (false, 'person', 6, null, false),
    );
    expect(
      studio.invoices.fold<int>(0, (sum, i) => sum + i.totalCents),
      0,
      reason: 'the invoice and its credit note',
    );
    expect((await studio.mine()).map((b) => b.state).toSet(), {
      SessionBookingState.cancelled,
    });
    expect((await studio.read()).dates.first.placesLeft, 6);
    expect(
      (await studio.courses.cancel(
        _ws,
        requestId: 'c',
        enrolmentId: booked.enrolmentId,
      )).replayed,
      isTrue,
    );
    expect(
      (await studio.join('r-3')).openMinor,
      9000,
      reason: 'it may be booked again',
    );
  });

  test(
    'given up after the deadline it stays owed, once, at its first evening',
    () async {
      final booked = await studio.join();
      final first = (await studio.read()).dates.first.sessionId;
      studio.now = DateTime.utc(2026, 12, 21, 8);
      final gone = await studio.courses.cancel(
        _ws,
        requestId: 'c',
        enrolmentId: booked.enrolmentId,
      );
      expect((gone.late, gone.sessions, gone.openMinor), (true, 6, 9000));
      expect((await studio.open()).openMinor, 18000);
      final owed = (await studio.roster.roster(_ws, first)).courseOwed.single;
      expect(
        (owed.memberId, owed.payment.openMinor, owed.payment.course),
        (_visitor, 9000, demoStudioCourseTitle),
      );
      expect(
        (await studio.read()).enrolment!.state,
        CourseEnrolmentState.cancelled,
      );
      await InMemoryPlaceSettlement(studio.roster).settle(
        _ws,
        requestId: 's',
        bookingId: owed.bookingId,
        how: SettleHow.invoice,
      );
      expect((await studio.roster.roster(_ws, first)).courseOwed, isEmpty);
      expect((await studio.open()).openMinor, 9000);
    },
  );

  test('a stranger to a place cannot give it up', () async {
    final booked = await studio.join();
    studio.courses.me = () => 'somebody-else';
    await expectLater(
      studio.courses.cancel(
        _ws,
        requestId: 'c',
        enrolmentId: booked.enrolmentId,
      ),
      _refused(DkCode.dko09, 'unknown'),
    );
  });

  test(
    'one evening given up changes no amount; the last one gives the course up',
    () async {
      await studio.join();
      for (var n = 2; n <= 6; n++) {
        await studio.book.cancel(
          _ws,
          requestId: 'c$n',
          bookingId: await studio.bookingOn(n),
        );
      }
      expect((await studio.read()).enrolment!.openMinor, 9000);
      await studio.book.cancel(
        _ws,
        requestId: 'c1',
        bookingId: await studio.bookingOn(1),
      );
      expect((await studio.read()).enrolment, isNull);
      expect((await studio.open()).openMinor, 9000, reason: 'Priya\'s alone');
    },
  );

  test('the desk calls off one evening, and the course stays owed; all six, and nothing is', () async {
    await studio.join();
    final desk = InMemoryBusinessCancel(studio.roster);
    for (var n = 1; n <= 6; n++) {
      expect((await studio.open()).openMinor, 18000);
      final evening = await studio.bookingOn(n);
      await desk.cancel(
        _ws,
        requestId: 'd$n',
        bookingId: evening,
        compensationMinor: 0,
      );
    }
    expect((await studio.open()).openMinor, 9000);
    expect((await studio.mine()).map((b) => b.state).toSet(), {
      SessionBookingState.cancelled,
    });
  });

  test('a course put on the timetable is booked at its own price; shortened, the dates nobody booked go', () async {
    TimetableEntry entry(int sessions) => TimetableEntry(
      id: 'entry-new',
      serviceId: demoStudioCourseServiceId,
      practitionerId: 'demo-studio-dalia',
      roomId: 'demo-studio-room-a',
      weekday: DateTime.friday,
      startMinute: 9 * 60 + 30,
      durationMinutes: 60,
      capacity: 4,
      validFrom: DateTime(2026, 12, 14),
      courseSeriesId: 'course-new',
      course: TimetableCourse(
        title: 'Morning breath',
        occurrences: sessions,
        priceMinor: 4500,
      ),
    );
    final london = workspaceLocationOf(demoStudioZone);
    studio.courses.follow(_ws, entry(4), london);
    Future<SessionCourse> added() async =>
        (await studio.courses.courses(_ws))
            .singleWhere((c) => c.id == 'course-new');
    expect(
      (await added()).dates.first.startsAt,
      DateTime.utc(2026, 12, 18, 9, 30),
    );
    studio.courses.follow(
      _ws,
      entry(3),
      london,
      closed: {DateTime(2026, 12, 25)},
    );
    expect((await added()).dates.map((d) => d.startsAt.day), [
      18,
      1,
      8,
    ], reason: 'it steps over the closed day');
    final booked = await studio.courses.book(
      _ws,
      requestId: 'n',
      courseSeriesId: 'course-new',
      memberId: _visitor,
      agreedMinor: 4500,
    );
    expect((booked.sessions, booked.openMinor), (3, 4500));
    studio.courses.follow(_ws, entry(2), london);
    expect(
      (await added()).dates,
      hasLength(3),
      reason: 'a date somebody booked stays',
    );
  });

  test('two starts of the Demo give the same totals', () async {
    Future<Object> totals(_Studio s) async {
      await s.join();
      final open = await s.open();
      final course = await s.read();
      return (
        open.places,
        open.openMinor,
        open.oldestSessionId,
        course.enrolment!.id,
        course.dates
            .map((d) => '${d.sessionId} ${d.startsAt} ${d.placesLeft}')
            .join(', '),
        s.money.invoices.map((i) => '${i.number} ${i.totalCents}').join(', '),
      );
    }

    expect(await totals(_Studio()), await totals(_Studio()));
  });

  testWidgets(
    'in the Demo itself Ada books the course, and the desk settles it with one invoice',
    (tester) async {
      final demo = await pumpDemoStudio(tester, await enterDemoStudio(tester));
      final ada = (await demo.read(myMemberProvider.future))!.id;
      final port = demo.read(sessionCoursePortProvider);
      final course = (await port.courses(_ws)).single;
      expect(course.dates, hasLength(6));
      expect(
        course.vatPercent,
        isNull,
        reason: 'the studio is registered for no VAT',
      );
      // the one place of the course that is owed, beside the twelve places in classes of the coming fortnight no pass pays for
      Future<(int, int)> open() async {
        final all = (await demo.read(openPlacesPortProvider).open(_ws)).single;
        expect(all.currency, 'GBP');
        return (all.places, all.openMinor);
      }

      expect(await open(), (13, 24400));

      final done = await demo
          .read(sessionCourseCommandsProvider)
          .book(_ws, course: course, memberId: ada);
      expect((done as CourseDone<CourseBooked>).answer.openMinor, 9000);
      final evening = await demo
          .read(sessionRosterPortProvider)
          .roster(_ws, course.dates[1].sessionId);
      final place = evening.places.singleWhere((p) => p.memberId == ada);
      expect(
        (place.person, place.payment!.course),
        ('Ada Lindqvist', demoStudioCourseTitle),
      );
      final paid = await demo
          .read(placeSettlementPortProvider)
          .settle(
            _ws,
            requestId: 's',
            bookingId: place.bookingId,
            how: SettleHow.invoice,
          );
      expect(paid.number, isNot(anyOf(isNull, demoStudioCourseInvoiceNumber)));
      expect(await open(), (13, 24400));
      final timetable = demo.read(sessionTimetableRepositoryProvider);
      final entry = (await timetable.entries(_ws))
          .singleWhere((e) => e.id == demoStudioCourseEntryId);
      await expectLater(
        timetable.saveEntry(
          _ws,
          TimetableEntryDraft(
            serviceId: entry.serviceId,
            practitionerId: entry.practitionerId,
            roomId: entry.roomId,
            courseSeriesId: entry.courseSeriesId,
            weekday: entry.weekday,
            startMinute: entry.startMinute,
            durationMinutes: entry.durationMinutes,
            capacity: entry.capacity,
            validFrom: entry.validFrom,
            course: const TimetableCourse(
              title: demoStudioCourseTitle,
              occurrences: 5,
            ),
          ),
          id: entry.id,
          expectedRevision: entry.revision,
        ),
        throwsA(
          isA<PostgrestException>().having(
            (e) => (e.details, e.hint),
            'details',
            ('course_occurrences_held', '6'),
          ),
        ),
      );
      // Priya's place is settled as a member of the studio too
      final priya = evening.places.singleWhere(
        (p) => p.memberId == demoStudioCourseOpen.memberId,
      );
      await demo
          .read(placeSettlementPortProvider)
          .settle(
            _ws,
            requestId: 'p',
            bookingId: priya.bookingId,
            how: SettleHow.invoice,
          );
      expect(await open(), (12, 15400), reason: 'nobody owes the course; the classes of the fortnight stay open');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'on Classes Ada opens an evening, books the whole course and cancels it in time',
    (tester) async {
      final outer = await enterDemoStudio(tester);
      final demo = await pumpDemoStudio(tester, outer);
      final course = (await demo.read(sessionCoursePortProvider).courses(_ws))
          .single;
      final evening = course.dates[1].sessionId;
      demo.read(routerProvider).go('${Routes.sessionBooking}?session=$evening');
      await tester.pumpAndSettle();
      Future<void> tap(String key) async {
        await tester.tap(find.byKey(ValueKey(key)));
        await tester.pumpAndSettle();
      }

      // the address opens the evening's own details, over the board that shows the evening too
      Finder inDetails(String key) => find.descendant(
        of: find.byKey(const ValueKey('class-offer')),
        matching: find.byKey(ValueKey(key)),
      );
      await tester.tap(inDetails('session-course-$evening'));
      await tester.pumpAndSettle();
      expect(find.text('Book the course: £90.00'), findsOneWidget);
      await tap('course-submit');
      expect(inDetails('session-cancel-$evening'), findsOneWidget);
      await tester.tap(find.byType(CloseButton).last);
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('session-cancel-$evening')), findsOneWidget, reason: 'the board says it as well');
      await tap('course-line-${course.id}');
      expect(find.text('6 dates to come'), findsOneWidget);
      expect(find.text('£90.00 open'), findsOneWidget);
      await tap('course-cancel-${course.id}');
      await tap('course-cancel-confirm');
      expect(find.byKey(ValueKey('course-line-${course.id}')), findsNothing);
      expect(find.byKey(ValueKey('session-course-$evening')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test('its first evening is the first Monday at least two days ahead', () {
    for (final (today, first) in [
      (14, 21),
      (15, 21),
      (18, 21),
      (19, 21),
      (20, 28),
      (21, 28),
      (22, 28),
    ]) {
      expect(
        demoStudioCourseStart(DateTime(2026, 12, today)),
        DateTime(2026, 12, first),
        reason: '$today December',
      );
    }
  });
}
