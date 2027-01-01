// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A studio with yoga beside languages, where a class is shown, planned and handed on: the two cards beside each other on
// the board, the day of rosters, an appointment given to somebody else, the request for a substitute, one date of a class,
// the timetable's form, and the notice that nobody was told. Each says the words of the activity in view, on a phone and
// on a desktop; the word for a teacher is never said of an organiser.
import 'dart:async';

import 'package:deskilo/app/calendar/class_date_form.dart';
import 'package:deskilo/app/calendar/class_published.dart';
import 'package:deskilo/app/calendar/class_words.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/core/ui/board/board_zones.dart';
import 'package:deskilo/features/sessions/domain/class_in_hand.dart';
import 'package:deskilo/features/sessions/domain/class_plan.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_leaders.dart';
import 'package:deskilo/features/sessions/domain/session_substitute.dart';
import 'package:deskilo/features/sessions/presentation/appointment_reassign_sheet.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/board_finders.dart';
import 'activity_words_kit.dart';

const _ws = 'ws-1';
const _ana = SessionLeader('p-ana', name: 'Ana');
const _tom = SessionLeader('p-tom', role: LeaderRole.organiser, name: 'Tom');

/// The hall, and Ana and Tom who both give the two classes.
const _rooms = [SessionRoom(id: 'hall', name: 'Hall', capacity: 14)];
const _people = [
  SessionPractitioner(id: 'p-ana', displayName: 'Ana', serviceIds: {'yoga', 'lang'}),
  SessionPractitioner(id: 'p-tom', displayName: 'Tom', serviceIds: {'yoga', 'lang'}),
];

/// Takes every request for a substitute.
class _TakesRequests implements SessionSubstitutePort {
  const _TakesRequests();

  @override
  Future<SubstituteAnswer> ask(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String note,
  }) async => SubstituteAnswer(sessionId: sessionId, eventId: 'e-1');
}

/// Both classes in the day of whoever gives them; [leaders] lead them where the server names more than Ana.
List<RosterDaySession> _day({List<SessionLeader> leaders = const []}) => [
  for (final s in activityServices)
    RosterDaySession(
      id: s.id,
      startsAt: activityClass(s).startsAt,
      endsAt: activityClass(s).endsAt,
      state: RosterSessionState.scheduled,
      service: s.name,
      practitioner: 'Ana',
      room: 'Hall',
      capacity: 8,
      booked: 2,
      attended: 0,
      leaders: leaders,
    ),
];

/// The studio's clock.
final _calendar = WorkspaceCalendar(
  timezone: 'Europe/Paris',
  openWeekdays: const [1, 2, 3, 4, 5, 6, 7],
  workHours: WorkHours.defaults,
  closures: const [],
);

/// Finds [text] in the tile of the session [id] in the day of rosters.
Finder _inTile(String id, String text) =>
    find.descendant(of: find.byKey(ValueKey('roster-session-$id')), matching: find.textContaining(text));

/// The title over the choices under [key].
Finder _titled(String key, String title) =>
    find.descendant(of: find.byKey(ValueKey(key)), matching: find.text(title));

/// Scrolls [what] into sight and taps it.
Future<void> _tap(WidgetTester tester, Finder what) async {
  await Scrollable.ensureVisible(tester.element(what), alignment: 0.5);
  await tester.pumpAndSettle();
  await press(tester, what);
}

/// Opens the form of one date of the weekly class of [service].
Future<void> _openDate(WidgetTester tester, String service) async {
  final s = activityServices.firstWhere((s) => s.id == service), day = _calendar.dateOf(activityStart);
  final session = PlannedSession(
    id: service,
    serviceId: service,
    serviceName: s.name,
    practitionerId: 'p-ana',
    startsAt: _calendar.at(day.year, day.month, day.day, 10),
    endsAt: _calendar.at(day.year, day.month, day.day, 11),
    capacity: 8,
    roomId: 'hall',
    entryId: service,
    recurrenceDate: day,
  );
  final facts = (
    entries: {
      service: TimetableEntry(
        id: service,
        serviceId: service,
        practitionerId: 'p-ana',
        roomId: 'hall',
        weekday: day.weekday,
        startMinute: 600,
        durationMinutes: 60,
        capacity: 8,
        validFrom: DateTime(day.year, day.month - 1, day.day),
      ),
    },
    services: {service: s.name},
    capacities: const {'hall': 14},
    from: DateTime(day.year, day.month, day.day - 7),
    last: DateTime(day.year, day.month, day.day + 7),
    today: DateTime(day.year, day.month, day.day - 1),
    now: DateTime.utc(day.year, day.month, day.day - 1),
    calendar: _calendar,
  );
  final ahead = classesAhead([session], const [], facts);
  unawaited(
    openClassDate(
      activityPage(tester).$1,
      workspaceId: _ws,
      hand: ClassInHand(ahead.single, published: session, held: const [], facts: facts),
      ground: (
        facts: facts,
        zone: BusinessZone(_calendar),
        ahead: ahead,
        holds: const [],
        booked: const [],
        practitioners: _people,
        rooms: _rooms,
      ),
      roster: false,
      save: (_, _) async => null,
    ),
  );
  await tester.pumpAndSettle();
}

/// Says that the classes of [services] were called off with the notices off.
Future<void> _published(WidgetTester tester, List<String> services) async {
  final (context, _) = activityPage(tester);
  unawaited(
    showPublished(
      context,
      published: PlanPublished(
        applied: 1,
        calledOff: [for (final id in services) (sessionId: id, startsAt: activityStart, serviceId: id)],
        notified: false,
      ),
      calendar: _calendar,
      words: ClassWords.at(context, (
        entries: const {},
        services: {for (final s in activityServices) s.id: s.name},
        capacities: const {},
        from: activityStart,
        last: activityStart,
        today: activityStart,
        now: activityStart,
        calendar: _calendar,
      )),
      workspaceId: _ws,
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 1440.0]) {
    group('at ${width.round()}', () {
      testWidgets('the two cards on the board each say who gives the class in their own word', (tester) async {
        await pumpActivities(tester, width, CategoryRead.activities, '/sessions/book');
        expect(boardEntryWords(tester, 'French A1'), contains('Tutor: Ana'));
        expect(boardEntryWords(tester, 'Morning yoga'), contains('Teacher: Ana'));
        for (final read in [CategoryRead.plain, CategoryRead.failed]) {
          await pumpActivities(tester, width, read, '/sessions/book');
          for (final name in ['French A1', 'Morning yoga']) {
            expect(boardEntryWords(tester, name), allOf(contains('Ana'), isNot(contains(': Ana'))));
          }
        }
      });

      testWidgets('a class an organiser leads beside its teacher names them both without the word', (tester) async {
        await pumpActivities(tester, width, CategoryRead.activities, '/sessions/book', leaders: const [_ana, _tom]);
        expect(boardEntryWords(tester, 'French A1'), allOf(contains('Ana and Tom'), isNot(contains('Tutor'))));
        await pumpActivities(tester, width, CategoryRead.activities, '/sessions/book', leaders: const [_ana]);
        expect(boardEntryWords(tester, 'French A1'), contains('Tutor: Ana'));
      });

      testWidgets('the day of rosters says who gives each class in its own word', (tester) async {
        Future<void> day(CategoryRead read, {List<SessionLeader> leaders = const []}) => pumpActivities(
          tester,
          width,
          read,
          '/sessions/roster',
          overrides: [rosterDayProvider.overrideWith((ref, _) async => _day(leaders: leaders))],
        );
        await day(CategoryRead.activities);
        expect(_inTile('lang', 'Hall · Tutor: Ana'), findsOneWidget);
        expect(_inTile('yoga', 'Hall · Teacher: Ana'), findsOneWidget);
        await day(CategoryRead.activities, leaders: const [_tom]);
        expect(_inTile('lang', 'Hall · Tom'), findsOneWidget, reason: 'an organiser is no tutor');
        for (final read in [CategoryRead.plain, CategoryRead.failed]) {
          await day(read);
          expect(_inTile('lang', 'Hall · Ana'), findsOneWidget);
        }
      });

      testWidgets('an appointment is handed to a tutor or to a teacher', (tester) async {
        Future<void> open(CategoryRead read, String service) async {
          await pumpActivities(
            tester,
            width,
            read,
            '/sessions/appointment',
            overrides: [sessionRoomsProvider.overrideWith((ref, _) async => _rooms)],
          );
          final (context, ref) = activityPage(tester);
          unawaited(
            AppointmentReassignSheet.open(
              context,
              ref,
              workspaceId: _ws,
              session: activityClass(activityServices.firstWhere((s) => s.id == service)),
              services: await ref.read(appointmentServicesProvider(_ws).future),
            ),
          );
          await tester.pumpAndSettle();
        }

        final sheet = find.byKey(const ValueKey('appointment-reassign-practitioner'));
        Finder labelled(String word) => _titled('appointment-reassign-practitioner', word);
        await open(CategoryRead.activities, 'lang');
        expect(sheet, findsOneWidget);
        expect(labelled('Tutor'), findsWidgets);
        expect(find.textContaining('goes to somebody else'), findsOneWidget);
        await open(CategoryRead.activities, 'yoga');
        expect(labelled('Teacher'), findsWidgets);
        for (final read in [CategoryRead.plain, CategoryRead.failed]) {
          await open(read, 'lang');
          expect(labelled('Practitioner'), findsWidgets);
          expect(find.textContaining('goes to another practitioner'), findsOneWidget);
        }
      });

      testWidgets('the request for a substitute calls nobody by the word of another activity', (tester) async {
        Future<void> ask(CategoryRead read) async {
          await pumpActivities(
            tester,
            width,
            read,
            '/sessions/roster',
            overrides: [
              rosterDayProvider.overrideWith((ref, _) async => _day()),
              rosterTeachesProvider.overrideWith((ref, _) async => true),
              sessionSubstitutePortProvider.overrideWithValue(const _TakesRequests()),
            ],
          );
          await _tap(tester, find.byKey(const ValueKey('roster-substitute-lang')));
        }

        final send = find.byKey(const ValueKey('substitute-send'));
        await ask(CategoryRead.activities);
        expect(saidUnder(tester, 'substitute-lead'), contains('the session stays with you'));
        expect(saidUnder(tester, 'substitute-lead'), isNot(contains('practitioner')));
        await press(tester, send);
        expect(find.textContaining('The session stays with you'), findsOneWidget);
        for (final read in [CategoryRead.plain, CategoryRead.failed]) {
          await ask(read);
          expect(saidUnder(tester, 'substitute-lead'), contains('You remain its practitioner'));
          await press(tester, send);
          expect(find.textContaining('You remain the practitioner'), findsOneWidget);
        }
      });

      for (final max in [1, 3]) {
        testWidgets('one date of a class, led by $max at most, is given by a tutor or a teacher', (tester) async {
          Future<void> open(CategoryRead read, String service) async {
            await pumpActivities(
              tester,
              width,
              read,
              '/sessions/appointment',
              overrides: [
                sessionEntryLeadersProvider.overrideWith(
                  (ref, _) async => EntryLeaders(
                    leaders: const [_ana],
                    capacity: 8,
                    maxLeaders: max,
                    date: const DateLeaders(leaders: [_ana], capacity: 8),
                  ),
                ),
              ],
            );
            await _openDate(tester, service);
          }

          // the one teacher has a title, each of several a choice of what they do
          Finder said(String word) => max == 1
              ? find.byWidgetPredicate(
                  (w) => w is Text && w.key == const ValueKey('planner-session-practitioner-title') && w.data == word,
                )
              : _titled('planner-session-leader-p-ana', word);
          await open(CategoryRead.activities, 'lang');
          expect(said('Tutor'), findsOneWidget);
          await open(CategoryRead.activities, 'yoga');
          expect(said('Teacher'), findsOneWidget);
          for (final read in [CategoryRead.plain, CategoryRead.failed]) {
            await open(read, 'lang');
            expect(said(max == 1 ? 'Practitioner' : 'Teacher'), findsOneWidget);
          }
        });

        testWidgets('the timetable asks who gives the class chosen, $max at most, in its own word', (tester) async {
          Future<void> open(CategoryRead read) async {
            await pumpActivities(
              tester,
              width,
              read,
              '/sessions/timetable',
              overrides: [
                sessionRoomsProvider.overrideWith((ref, _) async => _rooms),
                sessionPractitionersProvider.overrideWith((ref, _) async => _people),
                sessionMaxLeadersProvider.overrideWith((ref, _) => max),
              ],
            );
            await pressBoardTool(tester, 'new');
          }

          Future<void> choose(String service) async {
            await _tap(tester, find.byKey(ValueKey('session-timetable-service-$service')));
            final ana = find.byKey(const ValueKey('session-timetable-leader-p-ana'));
            if (max > 1 && ana.evaluate().isEmpty) {
              await _tap(tester, find.byKey(const ValueKey('session-timetable-practitioner-p-ana')));
            }
          }

          Finder said(String word) =>
              _titled(max == 1 ? 'session-timetable-practitioner-group' : 'session-timetable-leader-p-ana', word);
          await open(CategoryRead.activities);
          await choose('lang');
          expect(said('Tutor'), findsOneWidget);
          expect(_titled('session-timetable-service-group', 'Lesson'), findsOneWidget);
          await choose('yoga');
          expect(said('Teacher'), findsOneWidget);
          expect(_titled('session-timetable-service-group', 'Class'), findsOneWidget);
          for (final read in [CategoryRead.plain, CategoryRead.failed]) {
            await open(read);
            await choose('lang');
            expect(said(max == 1 ? 'Practitioner' : 'Teacher'), findsOneWidget);
          }
        });
      }

      testWidgets('the notice that nobody was told says students of the languages alone', (tester) async {
        Future<void> told(CategoryRead read, List<String> services, String sentence) async {
          await pumpActivities(tester, width, read, '/sessions/appointment');
          await _published(tester, services);
          expect(saidUnder(tester, 'planner-not-notified'), sentence);
        }

        const business = 'Members are not notified: notices are off.';
        await told(CategoryRead.activities, ['lang'], 'Students are not notified: notices are off.');
        await told(CategoryRead.activities, ['yoga'], business);
        await told(CategoryRead.activities, ['lang', 'yoga'], business);
        await told(CategoryRead.plain, ['lang'], business);
        await told(CategoryRead.failed, ['lang'], business);
      });
    });
  }
}
