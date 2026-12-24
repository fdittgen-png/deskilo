// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Dalia is away from Studio Brighton: her half day is approved, the same week she reports sick before tonight's class of
// twelve and asks for a substitute for two of her sessions. Ada, who owns the studio, declines the one nobody else gives
// and calls that date off, accepts the other and hands it to Emil. What needs you counts down with it and is empty once
// Dalia is back. At each step the planner, the roster, What needs you and Me say the same, and nobody but Dalia and Ada
// reads why, she only on the page of that absence.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_absences.dart';
import 'package:deskilo/core/demo/data/demo_class_week.dart';
import 'package:deskilo/core/demo/data/demo_me_calendar.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/sessions/data/in_memory_member_absences.dart';
import 'package:deskilo/features/sessions/domain/member_absences.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/providers/member_absence_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

const _ada = 'member-1', _ellie = 'brighton-customer-hughes';
const _lesson = 'brighton-dalia-lesson-early';

/// What a teacher of the studio may do.
const _teacher = {
  WorkspacePermission.viewRoster,
  WorkspacePermission.checkInSessions,
  WorkspacePermission.bookOwnAppointments,
};

Finder _key(String k) => find.byKey(ValueKey(k));

/// One Demo that several people of Studio Brighton look at, one after the other.
class _Studio {
  final DemoFixture fixture = DemoFixture.build()..revealStudio();

  DemoClassWeek get week => demoClassesOf(fixture.space(DemoSpaceKey.studio).money);
  InMemoryMemberAbsences get absences => demoAbsenceStoreOf(fixture.space(DemoSpaceKey.studio).money);
  DateTime get now => week.clock();

  /// The day of the business it is [days] from now.
  DateTime day([int days = 0]) {
    final wall = tz.TZDateTime.from(now, week.zone);
    return DateTime(wall.year, wall.month, wall.day + days);
  }

  /// [hour]:[minute] on [day] by the clock on the studio's wall.
  DateTime at(DateTime day, int hour, int minute) => tz.TZDateTime(week.zone, day.year, day.month, day.day, hour, minute);

  /// The overrides of the Demo as [memberId] uses it; Ada has the rights of an owner, anybody else [rights].
  List<Override> as(String memberId, [Set<WorkspacePermission>? rights]) {
    final people = fixture.space(DemoSpaceKey.studio).workspaces;
    final everybody = [people.myMember, ...people.otherMembers];
    // the account signed in is that of whoever looks, and of nobody else
    final account = fixture.profiles.myUserId;
    people.myMember = everybody.singleWhere((m) => m.id == memberId).copyWith(userId: account);
    people.otherMembers
      ..clear()
      ..addAll([
        for (final m in everybody)
          if (m.id != memberId) m.userId == account ? m.copyWith(userId: 'account-${m.id}') : m,
      ]);
    fixture.actor.memberId = memberId;
    fixture.workspaces.extraMyMemberships
      ..removeWhere((m) => m.workspaceId == demoStudioSpaceId)
      ..add(people.myMember);
    return [
      ...demoOverrides(fixture),
      if (memberId != _ada) myPermissionsProvider.overrideWithValue(rights ?? _teacher),
    ];
  }

  /// The studio read by [memberId] without a page.
  Future<ProviderContainer> reader(String memberId, [Set<WorkspacePermission>? rights]) async {
    final c = ProviderContainer(overrides: as(memberId, rights), retry: (_, _) => null);
    addTearDown(c.dispose);
    c
      ..listen(myPermissionsProvider, (_, _) {})
      ..listen(myMemberProvider, (_, _) {})
      ..listen(enabledFeaturesSyncProvider, (_, _) {});
    await pumpEventQueue();
    await c.read(activeWorkspaceIdProvider.notifier).select(demoStudioSpaceId);
    await pumpEventQueue();
    return c;
  }

  /// The app as [memberId] opens it at [location].
  Future<ProviderContainer> open(WidgetTester tester, String memberId, String location, [Set<WorkspacePermission>? rights]) async {
    // the notices of the person before are gone with their app
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(ProviderScope(key: UniqueKey(), overrides: as(memberId, rights), child: const DeskiloApp()));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    await c.read(activeWorkspaceIdProvider.notifier).select(demoStudioSpaceId);
    await tester.pumpAndSettle();
    await go(tester, c, location);
    return c;
  }
}

/// Goes to [location].
Future<void> go(WidgetTester tester, ProviderContainer c, String location) async {
  c.read(routerProvider).go(location);
  await tester.pumpAndSettle();
}

/// Shows [key] and taps it.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key).first);
  await tester.pumpAndSettle();
  await tester.tap(_key(key).first);
  await tester.pumpAndSettle();
}

/// Every word on the page and every word spoken for it.
List<String> _words(WidgetTester tester) => [
  for (final e in find.byType(Text, skipOffstage: false).evaluate())
    (e.widget as Text).data ?? (e.widget as Text).textSpan?.toPlainText() ?? '',
  for (final e in find.byType(Text, skipOffstage: false).evaluate()) ?(e.widget as Text).semanticsLabel,
  for (final e in find.byType(Tooltip, skipOffstage: false).evaluate()) ?(e.widget as Tooltip).message,
  for (final e in find.byType(Semantics, skipOffstage: false).evaluate()) ?(e.widget as Semantics).properties.label,
];

/// None of the reasons of this story, "Leave" and "Sick", is on the page [where], nor the word for a reason. "Other" is no
/// reason of anybody here, and Me has that word for something else.
void _noReason(WidgetTester tester, String where) {
  final words = _words(tester);
  expect(words, isNotEmpty);
  expect(words.where((w) => RegExp(r'\bsick', caseSensitive: false).hasMatch(w)), isEmpty, reason: where);
  expect(words.where((w) => const {'Leave', 'Reason'}.contains(w) || w.startsWith('Reason:')), isEmpty, reason: where);
  expect(_key('absence-kind'), findsNothing, reason: where);
}

void main() {
  test('the studio starts with the approved half day of Dalia, by its own clock', () async {
    final studio = _Studio();
    final c = await studio.reader(_ada);
    expect(c.read(enabledFeaturesSyncProvider), contains(WorkspaceFeature.memberAbsences));
    final half = (await c.read(memberAbsencePortProvider).absences(demoStudioSpaceId, from: studio.day(-7), to: studio.day(7))).single;
    expect((half.person, half.state, half.practitionerId, half.eventId), ('Dalia Okafor', AbsenceState.approved, 'demo-studio-dalia', null));
    // Saturday of this week until the middle of her hours, 10:00 to 13:00 in Brighton, whatever zone the device keeps
    final monday = studio.day(1 - studio.day().weekday);
    final saturday = DateTime(monday.year, monday.month, monday.day + 5);
    expect((half.firstDay, half.lastDay), (saturday, saturday));
    expect(half.startsAt.isAtSameMomentAs(studio.at(saturday, 0, 0)), isTrue);
    expect(half.endsAt!.isAtSameMomentAs(studio.at(saturday, 11, 30)), isTrue);
    expect(await c.read(absenceSessionsProvider((workspaceId: demoStudioSpaceId, absenceId: half.id)).future), isEmpty);
    expect(await c.read(sessionsWithoutTeacherProvider(demoStudioSpaceId).future), isEmpty);
  });

  test('what is asked for in the Demo is a request whoever decides answers, and the answer is the absence', () async {
    final studio = _Studio();
    var c = await studio.reader(demoStudioDaliaMemberId);
    final friday = studio.day(9);
    Future<MemberAbsence> ask(String request, AbsencePart part, {DateTime? day}) => c.read(memberAbsencePortProvider).request(
      demoStudioSpaceId,
      requestId: request,
      wish: AbsenceWish(kind: AbsenceKind.leave, first: day ?? friday, last: day ?? friday, part: part),
    );
    final asked = await ask('yes', AbsencePart.afternoon);
    // her Friday is 17:00 to 20:00
    expect(asked.startsAt.isAtSameMomentAs(studio.at(friday, 18, 30)), isTrue);
    final declined = await ask('no', AbsencePart.day, day: studio.day(8));
    final back = await ask('back', AbsencePart.day, day: studio.day(12));
    final lateBack = await ask('late', AbsencePart.day, day: studio.day(13));
    await c.read(memberAbsencePortProvider).withdraw(demoStudioSpaceId, requestId: 'w', absenceId: back.id);
    await expectLater(
      ask('sunday', AbsencePart.morning, day: DateTime(friday.year, friday.month, friday.day + 2)),
      throwsA(isA<PostgrestException>().having((e) => '${e.details}', 'details', contains('no_hours'))),
    );
    Future<Map<String, WorkspaceEvent>> events() async => {
      for (final e in await c.read(eventRepositoryProvider).fetchEvents(demoStudioSpaceId))
        if (e.type == EventType.memberAbsence) '${e.payload['absence_id']}': e,
    };
    final filed = await events();
    expect(filed[asked.id]!.isPending, isTrue);
    expect(filed[asked.id]!.subjectMemberId, demoStudioDaliaMemberId);
    expect(filed[asked.id]!.payload.values.map((v) => '$v'), isNot(contains('leave')));
    expect(filed[back.id]!.status, EventStatus.withdrawn);
    await c.read(eventRepositoryProvider).withdraw(demoStudioSpaceId, filed[lateBack.id]!.id, requestId: 'x');

    c = await studio.reader(_ada);
    await c.read(eventRepositoryProvider).respond(filed[asked.id]!.id, accept: true);
    await c.read(eventRepositoryProvider).respond(filed[declined.id]!.id, accept: false);
    Future<Map<String, MemberAbsence>> all() async => {
      for (final a in await c.read(memberAbsencePortProvider).absences(demoStudioSpaceId, from: studio.day(), to: studio.day(40))) a.id: a,
    };
    var now = await all();
    expect([for (final a in [asked, declined, back, lateBack]) now[a.id]!.state],
        [AbsenceState.approved, AbsenceState.declined, AbsenceState.withdrawn, AbsenceState.withdrawn]);

    // more days wait beside the approved end until somebody answers
    c = await studio.reader(demoStudioDaliaMemberId);
    final until = DateTime(friday.year, friday.month, friday.day + 1);
    await c.read(memberAbsencePortProvider).extend(demoStudioSpaceId, requestId: 'more', absenceId: asked.id, until: until);
    now = await all();
    expect((now[asked.id]!.lastDay, now[asked.id]!.askedUntil), (friday, until));
    final more = now[asked.id]!.eventId!;
    c = await studio.reader(_ada);
    await c.read(eventRepositoryProvider).respond(more, accept: true);
    expect(((await all())[asked.id]!.lastDay, (await all())[asked.id]!.askedUntil), (until, null));
  });

  test('while Dalia is away nobody books an appointment with her, and none is handed to her', () async {
    final studio = _Studio();
    var c = await studio.reader(_ada);
    final wednesday = studio.day(1 + (DateTime.wednesday - studio.day().weekday - 1) % 7);
    final after = DateTime(wednesday.year, wednesday.month, wednesday.day + 7);
    Future<List<FreeTime>> free() => c.read(appointmentPortProvider).freeTimes(demoStudioSpaceId,
        serviceId: demoBrightonPrivateLessonId, practitionerId: 'demo-studio-dalia', day: after);
    expect(await free(), isNotEmpty);
    c = await studio.reader(demoStudioDaliaMemberId);
    final sick = await c.read(memberAbsencePortProvider).report(demoStudioSpaceId, requestId: 'r', kind: AbsenceKind.sick);
    c = await studio.reader(_ellie, const {});
    expect(await free(), isEmpty);
    c = await studio.reader(_ada);
    await expectLater(
      c.read(appointmentReassignPortProvider).reassign(demoStudioSpaceId, requestId: 'a',
          sessionId: studio.week.book.offered.singleWhere((s) => s.id.contains('brighton-emil-lesson')).id,
          practitionerId: 'demo-studio-dalia'),
      throwsA(isA<PostgrestException>()),
    );
    await c.read(memberAbsencePortProvider).comeBack(demoStudioSpaceId, requestId: 'b', absenceId: sick.id);
    expect(await free(), isNotEmpty);
  });

  test('a substitute is asked for once while nobody has answered, and for one\'s own sessions only', () async {
    final studio = _Studio();
    var c = await studio.reader(demoStudioDaliaMemberId);
    await studio.week.book.refresh();
    final flow = studio.week.book.offered.firstWhere((s) => s.serviceId == demoStudioYogaFlowId && s.startsAt.isAfter(studio.now));
    Future<String> ask(String request, String session) async => (await c
        .read(sessionSubstitutePortProvider)
        .ask(demoStudioSpaceId, requestId: request, sessionId: session, note: 'x')).eventId;
    final event = await ask('s1', flow.id);
    expect(await ask('s1', flow.id), event);
    Matcher refused(String reason) => throwsA(isA<PostgrestException>()
        .having((e) => (e.code, '${e.details}'), 'refusal', (DkCode.dko14, '{"reason": "$reason"}')));
    await expectLater(ask('s2', flow.id), refused('asked'));
    c = await studio.reader(demoStudioEmilMemberId);
    await expectLater(ask('s3', flow.id), refused('unknown'));
    c = await studio.reader(_ada);
    await c.read(eventRepositoryProvider).respond(event, accept: false);
    c = await studio.reader(demoStudioDaliaMemberId);
    expect(await ask('s4', flow.id), isNot(event));
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: sick before a class of twelve, two requests, one class called off, one lesson with Emil, and back', (tester) async {
      tester.view
        ..physicalSize = size
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final studio = _Studio();
      final planner = Routes.calendarSessionsOn(studio.day());

      // Ada finds the half day in the week of the sessions, and nothing to settle
      var c = await studio.open(tester, _ada, Routes.sessionRoster);
      expect(_key('absence-week'), findsOneWidget);
      expect(find.textContaining('Dalia Okafor'), findsWidgets);
      _noReason(tester, 'the week of Ada');
      Future<int> open() async {
        // listened to while it is read, as a page does
        final read = c.listen(sessionsWithoutTeacherProvider(demoStudioSpaceId).future, (_, _) {});
        try {
          return (await read.read()).length;
        } finally {
          read.close();
        }
      }
      expect(await open(), 0);

      // Dalia reports sick from Me's page of her time away
      c = await studio.open(tester, demoStudioDaliaMemberId, Routes.myAbsences);
      expect(find.text('Approved'), findsOneWidget);
      await _tap(tester, 'absence-report');
      await _tap(tester, 'absence-report-kind');
      await _tap(tester, 'absence-kind-sick');
      await _tap(tester, 'absence-report-send');
      final sick = (await c.read(memberAbsencePortProvider).absences(demoStudioSpaceId, from: studio.day(), to: studio.day()))
          .singleWhere((a) => a.state == AbsenceState.inForce);
      expect(sick.firstDay, studio.day());

      // the sessions it touches: tonight's class of twelve, and her private lessons among them
      await go(tester, c, Routes.absenceOf(sick.id));
      final touched = await c.read(memberAbsencePortProvider).sessions(demoStudioSpaceId, absenceId: sick.id);
      final flow = touched.first;
      expect((flow.service, flow.kind, flow.withoutTeacher), ('Yoga Flow', TouchedKind.lesson, true));
      expect(studio.week.book.sessionOf(flow.sessionId)!.capacity, 12);
      final lesson = touched.firstWhere((s) => s.kind == TouchedKind.appointment && s.sessionId.contains(_lesson));
      expect(lesson.withoutTeacher, isTrue);
      // the mat class of Thursday has Emil beside her
      expect(touched.any((s) => s.otherTeacher), isTrue);

      // she asks for a substitute for both
      for (final s in [flow, lesson]) {
        await _tap(tester, 'touched-substitute-${s.sessionId}');
        await _tap(tester, 'substitute-send');
        await tester.pump(const Duration(seconds: 12));
        await tester.pumpAndSettle();
      }

      // What needs you has one entry for the sessions without a teacher, and the two requests
      c = await studio.open(tester, _ada, Routes.attention);
      _noReason(tester, 'what needs Ada');
      final before = await open();
      expect(before, greaterThan(2));
      final entry = find.textContaining('$before sessions have no teacher after an absence');
      // on a phone the entry is further down the list
      for (var n = 0; n < 20 && entry.evaluate().isEmpty; n++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -200), warnIfMissed: false);
        await tester.pumpAndSettle();
      }
      expect(entry, findsOneWidget);
      String of(TouchedSession s) => c.read(eventsProvider).value!.singleWhere((e) =>
          e.type == EventType.sessionSubstitute && e.isPending && e.payload['session_id'] == s.sessionId).id;
      await go(tester, c, Routes.events);
      final (flowAsked, lessonAsked) = (of(flow), of(lesson));
      _noReason(tester, 'the requests');
      await _tap(tester, 'pending-decisions-section-event-reject-$flowAsked');
      if (_key('request-decide-decline').evaluate().isNotEmpty) await _tap(tester, 'request-decide-decline');
      await _tap(tester, 'pending-decisions-section-event-accept-$lessonAsked');
      if (_key('request-decide-accept').evaluate().isNotEmpty) await _tap(tester, 'request-decide-accept');
      EventStatus answerOf(String id) =>
          studio.fixture.space(DemoSpaceKey.studio).events.events.singleWhere((e) => e.id == id).status;
      expect((answerOf(flowAsked), answerOf(lessonAsked)), (EventStatus.rejected, EventStatus.confirmed));
      expect(await open(), before, reason: 'an answer alone settles no session');

      // nobody else gives the class: she calls the date off, on the planner's own timetable
      final timetable = studio.week.timetable;
      final weekly = (await timetable.entries(demoStudioSpaceId))
          .singleWhere((e) => e.serviceId == demoStudioYogaFlowId && e.weekday == studio.day().weekday);
      await timetable.saveDate(demoStudioSpaceId, weekly.id,
          expectedRevision: weekly.revision, recurrenceDate: studio.day(), change: const DateCancelled());
      c.invalidate(absenceSessionsProvider);
      await tester.pumpAndSettle();
      expect(await open(), before - 1);

      // the lesson goes to Emil, in the sheet the desk uses
      await go(tester, c, Routes.openSessions);
      expect(_key('touched-${flow.sessionId}'), findsNothing);
      _noReason(tester, 'the sessions without a teacher');
      await _tap(tester, 'touched-reassign-${lesson.sessionId}');
      await _tap(tester, 'appointment-reassign-practitioner');
      await _tap(tester, 'appointment-reassign-practitioner-demo-studio-emil');
      await _tap(tester, 'appointment-reassign-submit');
      expect(studio.week.book.sessionOf(lesson.sessionId)!.practitionerId, 'demo-studio-emil');
      expect(_key('touched-${lesson.sessionId}'), findsNothing);
      expect(await open(), before - 2);

      // planner, classes and roster agree: tonight has no Yoga flow
      final planned = await c.read(sessionPlanReaderProvider).sessions(demoStudioSpaceId, from: studio.now, to: studio.now.add(const Duration(days: 1)));
      expect(planned.map((s) => s.id), isNot(contains(flow.sessionId)));
      Future<Iterable<String>> roster({bool mine = false}) async => (await c.read(sessionRosterPortProvider)
          .day(demoStudioSpaceId, from: studio.now, to: studio.now.add(const Duration(days: 1)), mine: mine)).map((s) => s.id);
      expect(await roster(), isNot(contains(flow.sessionId)));

      // nobody asked for the reason so far; Ada reads it on the page of that absence
      expect(studio.absences.kindsRead.where((id) => id == sick.id), hasLength(1), reason: 'Dalia opened her own');
      for (final page in [planner, Routes.sessionRoster, Routes.attention, Routes.me]) {
        await go(tester, c, page);
        _noReason(tester, 'Ada on $page');
      }
      expect(studio.absences.kindsRead.where((id) => id == sick.id), hasLength(1));
      await go(tester, c, Routes.absenceOf(sick.id));
      expect(find.textContaining('Sick'), findsOneWidget);

      // a colleague and a customer find no reason, and no absence
      for (final (who, rights) in [(demoStudioEmilMemberId, _teacher), (_ellie, const <WorkspacePermission>{})]) {
        c = await studio.open(tester, who, planner, rights);
        for (final page in [planner, Routes.sessionRoster, Routes.attention, Routes.events, Routes.me, Routes.absenceOf(sick.id)]) {
          await go(tester, c, page);
          _noReason(tester, '$who on $page');
        }
        expect(await c.read(memberAbsencePortProvider).absences(demoStudioSpaceId, from: studio.day(-7), to: studio.day(30)), isEmpty);
        await expectLater(c.read(memberAbsencePortProvider).kind(demoStudioSpaceId, absenceId: sick.id), throwsA(isA<PostgrestException>()));
      }

      // Me agrees with her roster: the class is gone from her calendar. She is back, and nothing needs Ada any more
      c = await studio.open(tester, demoStudioDaliaMemberId, Routes.myAbsences);
      expect(await roster(mine: true), isNot(contains(flow.sessionId)));
      final mine = await DemoMeCalendarRepository(studio.fixture, studio.fixture.stores.home.billingAccess)
          .page(studio.now, studio.now.add(const Duration(days: 8)));
      final teaching = [for (final i in mine.items) if (i.kind == MeCalendarKind.teaching) i.id];
      expect(teaching, isNotEmpty);
      expect(teaching, isNot(contains(flow.sessionId)));
      await _tap(tester, 'absence-back-${sick.id}');
      await _tap(tester, 'absence-back-send');
      c = await studio.open(tester, _ada, Routes.attention);
      expect(find.textContaining('after an absence'), findsNothing);
      await go(tester, c, Routes.openSessions);
      expect(_key('absence-open-none'), findsOneWidget);
      expect(await open(), 0);
      expect(studio.week.book.sessionOf(lesson.sessionId)!.practitionerId, 'demo-studio-emil');
      expect(tester.takeException(), isNull);
    });
  }
}
