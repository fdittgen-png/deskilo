// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time a person is away. In memory as the server keeps it: one answer for one request id, a request nobody answered
// never approved, further days beside the approved end, the reason told by its own read alone. On the pages, at 390 and
// at 1440: asked for, reported, ended and withdrawn, what was typed kept after a refusal and a lost answer; the planner
// and a colleague without any of the three words; whoever decides with the sessions before the answer; one entry under
// What needs you, gone with the last session settled; and nothing at all while the feature is off.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/attention_sources/absence_attention_source.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/sessions/data/in_memory_member_absences.dart';
import 'package:deskilo/features/sessions/domain/member_absences.dart';
import 'package:deskilo/features/sessions/providers/member_absence_providers.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _ws = 'ws-1';
final _today = DateTime(kTestNow.year, kTestNow.month, kTestNow.day);
DateTime _day(int ahead) => DateTime(_today.year, _today.month, _today.day + ahead);

/// Who the business is made of in this file.
const AbsenceReader _dalia = (memberId: 'm-dalia', manages: false, plans: false, decides: false);
const AbsenceReader _planner = (memberId: 'm-ada', manages: false, plans: true, decides: false);
const AbsenceReader _decider = (memberId: 'm-ada', manages: true, plans: true, decides: true);
const AbsenceReader _colleague = (memberId: 'm-ben', manages: false, plans: false, decides: false);

/// The three words nobody else may read, as a page would write them.
final _reasonWords = RegExp(r'\b(leave|sick|other)\b', caseSensitive: false);

/// Dalia's request for time away, as whoever decides receives it.
WorkspaceEvent _asked() => WorkspaceEvent(
  id: 'e',
  workspaceId: _ws,
  actorMemberId: 'm-dalia',
  subjectMemberId: 'm-dalia',
  type: EventType.memberAbsence,
  action: EventAction.submitted,
  status: EventStatus.pending,
  payload: const {'absence_id': 'a-1'},
  createdAt: kTestNow,
);

/// The absences of the studio, the reader changed as the story goes on.
class _Studio {
  _Studio(this.reader) {
    absences = InMemoryMemberAbsences(
      now: () => kTestNow,
      reader: () => reader,
      personOf: (id) => id == 'm-dalia' ? 'Dalia' : id,
      practitionerOf: (id) => id == 'm-dalia' ? 'p-dalia' : null,
      middayOf: (_, day) => DateTime(day.year, day.month, day.day, 13),
      sessionsOf: (id, from, to) async => id == 'm-dalia' ? [for (final s in sessions) if (_meets(s, from, to)) s] : const [],
    );
  }

  AbsenceReader reader;
  late final InMemoryMemberAbsences absences;

  /// The sessions Dalia leads.
  final List<TouchedSession> sessions = [_session('s-yoga', 1), _session('s-flow', 1, otherTeacher: true)];

  static bool _meets(TouchedSession s, DateTime from, DateTime? to) =>
      s.endsAt.isAfter(from) && (to == null || s.startsAt.isBefore(to));

  /// An absence of Dalia over whole days, answered as [approve] says; null leaves it waiting.
  Future<String> dalia({int first = 1, int last = 1, AbsencePart part = AbsencePart.day, bool? approve}) async {
    final before = reader;
    reader = _dalia;
    final a = await absences.request(_ws,
        requestId: 'r-$first-$last-${part.wire}-$approve',
        wish: AbsenceWish(kind: AbsenceKind.sick, first: _day(first), last: _day(last), part: part));
    if (approve != null) absences.decide(a.id, approve: approve);
    reader = before;
    return a.id;
  }
}

TouchedSession _session(String id, int ahead, {bool otherTeacher = false}) => TouchedSession(
  sessionId: id,
  kind: TouchedKind.lesson,
  service: 'Yoga $id',
  startsAt: _day(ahead).add(const Duration(hours: 10)),
  endsAt: _day(ahead).add(const Duration(hours: 11)),
  practitionerId: 'p-dalia',
  teaches: true,
  otherTeacher: otherTeacher,
  booked: 12,
);

/// Loses the first answer of every command, or refuses it, and keeps the request ids.
class _Unlucky implements MemberAbsencePort {
  _Unlucky(this.inner, {this.refuseFirst = false});

  final MemberAbsencePort inner;
  final bool refuseFirst;
  final List<String> ids = [];

  Future<MemberAbsence> _first(String id, Future<MemberAbsence> Function() act) async {
    ids.add(id);
    if (ids.length == 1 && refuseFirst) {
      throw const PostgrestException(message: 'refused', code: DkCode.dko19, details: '{"reason": "past"}');
    }
    final answer = await act();
    if (ids.length == 1) throw Exception('SocketException: connection reset');
    return answer;
  }

  @override
  Future<MemberAbsence> request(String workspaceId, {required String requestId, required AbsenceWish wish}) =>
      _first(requestId, () => inner.request(workspaceId, requestId: requestId, wish: wish));

  @override
  Future<MemberAbsence> report(String workspaceId, {required String requestId, required AbsenceKind kind, String? memberId}) =>
      _first(requestId, () => inner.report(workspaceId, requestId: requestId, kind: kind, memberId: memberId));

  @override
  Future<MemberAbsence> extend(String workspaceId, {required String requestId, required String absenceId, required DateTime until}) =>
      _first(requestId, () => inner.extend(workspaceId, requestId: requestId, absenceId: absenceId, until: until));

  @override
  Future<MemberAbsence> comeBack(String workspaceId, {required String requestId, required String absenceId}) =>
      _first(requestId, () => inner.comeBack(workspaceId, requestId: requestId, absenceId: absenceId));

  @override
  Future<MemberAbsence> withdraw(String workspaceId, {required String requestId, required String absenceId}) =>
      _first(requestId, () => inner.withdraw(workspaceId, requestId: requestId, absenceId: absenceId));

  @override
  Future<List<MemberAbsence>> absences(String workspaceId, {required DateTime from, required DateTime to}) =>
      inner.absences(workspaceId, from: from, to: to);

  @override
  Future<List<TouchedSession>> sessions(String workspaceId, {required String absenceId}) =>
      inner.sessions(workspaceId, absenceId: absenceId);

  @override
  Future<AbsenceKind?> kind(String workspaceId, {required String absenceId}) => inner.kind(workspaceId, absenceId: absenceId);
}

/// The features of a studio that keeps absences, without the ones [without] names.
Set<WorkspaceFeature> _features([Set<WorkspaceFeature> without = const {}]) =>
    WorkspaceFeature.values.toSet()..removeAll({WorkspaceFeature.recordingPrivacy, ...without});

/// Opens the app on [at] with [port], in a window as wide as [width].
Future<void> _open(WidgetTester tester, MemberAbsencePort port, String at, {double width = 390, Set<WorkspaceFeature> without = const {}}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(),
        memberAbsencePortProvider.overrideWithValue(port),
        enabledFeaturesSyncProvider.overrideWithValue(_features(without)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await _settle(tester);
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(at));
  await _settle(tester);
}

/// Lets reads and the opening of a page or a sheet come to rest.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The router, as the page on top sees it.
GoRouter _router(WidgetTester tester) => GoRouter.of(tester.element(find.byType(Scaffold).last));

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pump();
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

/// Every text on the page, spoken or drawn.
List<String> _said(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.byType(Text))) '${t.data ?? t.textSpan?.toPlainText() ?? ''} ${t.semanticsLabel ?? ''}',
  for (final t in tester.widgetList<Tooltip>(find.byType(Tooltip))) t.message ?? '',
  for (final s in tester.widgetList<Semantics>(find.byType(Semantics))) s.properties.label ?? '',
];

void main() {
  final refused = throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dko19));

  group('in memory, as the server keeps it', () {
    test('one request id answers once, and holds no other request', () async {
      final studio = _Studio(_dalia);
      final wish = AbsenceWish(kind: AbsenceKind.leave, first: _day(1), last: _day(2));
      final first = await studio.absences.request(_ws, requestId: 'r', wish: wish);
      expect((await studio.absences.request(_ws, requestId: 'r', wish: wish)).id, first.id);
      expect(await studio.absences.absences(_ws, from: _day(0), to: _day(9)), hasLength(1));
      await expectLater(
        studio.absences.request(_ws, requestId: 'r', wish: AbsenceWish(kind: AbsenceKind.sick, first: _day(1), last: _day(2))),
        throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkg30)),
      );
    });

    test('the morning ends at the middle of the person\'s own hours', () async {
      final studio = _Studio(_dalia);
      final a = await studio.absences.request(_ws,
          requestId: 'r', wish: AbsenceWish(kind: AbsenceKind.leave, first: _day(1), last: _day(1), part: AbsencePart.morning));
      expect(a.endsAt, _day(1).add(const Duration(hours: 13)));
      await expectLater(
        studio.absences.request(_ws,
            requestId: 'r2', wish: AbsenceWish(kind: AbsenceKind.leave, first: _day(1), last: _day(2), part: AbsencePart.morning)),
        refused,
      );
    });

    test('further days stand beside the approved end until they are approved', () async {
      final studio = _Studio(_dalia);
      final id = await studio.dalia(approve: true);
      final asked = await studio.absences.extend(_ws, requestId: 'more', absenceId: id, until: _day(3));
      expect((asked.askedUntil, asked.lastDay), (_day(3), _day(1)));
      await expectLater(studio.absences.extend(_ws, requestId: 'more2', absenceId: id, until: _day(4)), refused);
      studio.absences.decide(id, approve: true);
      final after = (await studio.absences.absences(_ws, from: _day(0), to: _day(9))).single;
      expect((after.askedUntil, after.lastDay), (null, _day(3)));
    });

    test('the reason is told to the person and to whoever decides, to nobody else', () async {
      final studio = _Studio(_planner);
      final id = await studio.dalia(approve: true);
      await expectLater(studio.absences.kind(_ws, absenceId: id), refused);
      expect((await studio.absences.absences(_ws, from: _day(0), to: _day(9))).single.state, AbsenceState.away);
      studio.reader = _colleague;
      expect(await studio.absences.absences(_ws, from: _day(0), to: _day(9)), isEmpty);
      await expectLater(studio.absences.sessions(_ws, absenceId: id), refused);
      studio.reader = _decider;
      expect(await studio.absences.kind(_ws, absenceId: id), AbsenceKind.sick);
    });
  });

  test('the server\'s answers are read as they are sent', () {
    final a = MemberAbsence.fromJson(const {
      'absence_id': 'a', 'member_id': 'm', 'practitioner_id': null, 'person': 'Dalia', 'starts_at': '2026-12-22T23:00:00Z',
      'ends_at': null, 'mine': false, 'state': 'declined', 'first_day': '2026-12-23', 'last_day': null, 'review_on': null,
      'event_id': 'e', 'asked_until': null, 'unanswered': true,
    });
    expect((a.state, a.unanswered, a.endsAt, a.eventId), (AbsenceState.declined, true, null, 'e'));
    final away = MemberAbsence.fromJson(const {
      'absence_id': 'a', 'member_id': 'm', 'practitioner_id': 'p', 'person': 'Dalia', 'starts_at': '2026-12-22T23:00:00Z',
      'ends_at': '2026-12-23T23:00:00Z', 'mine': false, 'state': 'away',
    });
    expect((away.state, away.takesTime), (AbsenceState.away, true));
    final s = TouchedSession.fromJson(const {
      'session_id': 's', 'what': 'appointment', 'service': 'Massage', 'starts_at': '2026-12-23T09:00:00Z',
      'ends_at': '2026-12-23T10:00:00Z', 'practitioner_id': 'p', 'role': 'teacher', 'lead': true, 'other_teacher': false,
      'booked': 1, 'people': [{'booking_id': 'b', 'member_id': 'm2', 'person': 'Emil'}],
    });
    expect((s.kind, s.withoutTeacher, s.people?.single.person), (TouchedKind.appointment, true, 'Emil'));
  });

  for (final width in const [390.0, 1440.0]) {
    group('at ${width.toInt()}', () {
      testWidgets('showAbsenceAskSheet: a person asks for a morning in Me; a lost answer is sent again under the same id', (tester) async {
        final studio = _Studio(_dalia);
        final port = _Unlucky(studio.absences);
        await _open(tester, port, Routes.myAbsences, width: width);
        expect(find.textContaining('Your time away at '), findsOneWidget);
        await _tap(tester, 'absence-ask');
        // without a reason nothing is sent
        await _tap(tester, 'absence-ask-send');
        expect(port.ids, isEmpty);
        await _tap(tester, 'absence-part-morning');
        await _tap(tester, 'absence-kind-leave');
        await _tap(tester, 'absence-ask-send');
        expect(find.textContaining('never saved twice'), findsOneWidget);
        expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('absence-part-morning'))).selected, isTrue);
        await _tap(tester, 'absence-ask-send');
        expect(port.ids.toSet(), hasLength(1));
        expect(port.ids, hasLength(2));
        final a = (await studio.absences.absences(_ws, from: _day(0), to: _day(9))).single;
        expect(a.endsAt, _day(1).add(const Duration(hours: 13)));
        expect(find.text('Waiting for an answer'), findsOneWidget);
        expect(find.text('Approved'), findsNothing);
      });

      testWidgets('a refusal stays in the sheet with what was typed', (tester) async {
        final studio = _Studio(_dalia);
        await _open(tester, _Unlucky(studio.absences, refuseFirst: true), Routes.myAbsences, width: width);
        await _tap(tester, 'absence-ask');
        await _tap(tester, 'absence-kind-other');
        await _tap(tester, 'absence-ask-send');
        expect(find.text('This time is already over.'), findsOneWidget);
        expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('absence-kind-other'))).selected, isTrue);
      });

      testWidgets('showAbsenceReportSheet and showAbsenceBackSheet: reported now, then back', (tester) async {
        final studio = _Studio(_dalia);
        await _open(tester, studio.absences, Routes.myAbsences, width: width);
        await _tap(tester, 'absence-report');
        await _tap(tester, 'absence-kind-sick');
        await _tap(tester, 'absence-report-send');
        final a = (await studio.absences.absences(_ws, from: _day(0), to: _day(1))).single;
        expect((a.state, a.endsAt), (AbsenceState.inForce, null));
        expect(find.text('Reported, no end yet'), findsOneWidget);
        await _tap(tester, 'absence-back-${a.id}');
        await _tap(tester, 'absence-back-send');
        expect(find.text('Over'), findsOneWidget);
      });

      testWidgets('showAbsenceExtendSheet and showAbsenceWithdrawSheet: what nobody answered never reads as approved; more days stand beside the end; withdrawn', (tester) async {
        final studio = _Studio(_dalia);
        final silent = await studio.dalia(first: 5, last: 5);
        studio.absences.letLapse(silent);
        final id = await studio.dalia(approve: true);
        await _open(tester, studio.absences, Routes.myAbsences, width: width);
        expect(find.descendant(of: find.byKey(ValueKey('absence-$silent')), matching: find.text('Not answered, so it does not stand')), findsOneWidget);
        await _tap(tester, 'absence-extend-$id');
        await _tap(tester, 'absence-extend-send');
        expect(find.byKey(ValueKey('absence-asked-$id')), findsOneWidget);
        expect(find.descendant(of: find.byKey(ValueKey('absence-$id')), matching: find.text('Approved')), findsOneWidget);
        await _tap(tester, 'absence-withdraw-$id');
        await _tap(tester, 'absence-withdraw-send');
        expect(find.text('Withdrawn'), findsOneWidget);
      });

      testWidgets('the planner sees the days shaded and the sessions, and no reason anywhere', (tester) async {
        final studio = _Studio(_planner);
        final id = await studio.dalia(first: 0, approve: true);
        await _open(tester, studio.absences, Routes.sessionRoster, width: width);
        expect(find.byKey(const ValueKey('absence-away-m-dalia')), findsOneWidget);
        Color? shade(DateTime day) {
          final box = tester.widget<Container>(find.byKey(ValueKey('absence-day-m-dalia-${absenceDay(day)}')));
          return (box.decoration! as BoxDecoration).color;
        }

        // the other day is one of the same week, whichever day the test runs on
        expect(shade(_day(0)), isNotNull);
        expect(shade(_day(_day(0).weekday == DateTime.monday ? 1 : -1)), isNull);
        expect(_said(tester).where(_reasonWords.hasMatch), isEmpty);
        await _tap(tester, 'absence-week-open-$id');
        expect(find.byKey(const ValueKey('touched-s-yoga')), findsOneWidget);
        expect(find.byKey(const ValueKey('touched-planner-s-yoga')), findsOneWidget);
        expect(find.byKey(const ValueKey('absence-kind')), findsNothing);
        expect(_said(tester).where(_reasonWords.hasMatch), isEmpty);
        expect(studio.absences.kindsRead, isEmpty);
        expect(find.byKey(ValueKey('absence-withdraw-$id')), findsNothing);
      });

      testWidgets('each absence of one person in the week opens, and is spoken by its own days', (tester) async {
        final studio = _Studio(_planner);
        // the two halves of today, which stand in one week whichever day the test runs on
        final ids = [
          for (final part in [AbsencePart.morning, AbsencePart.afternoon])
            await studio.dalia(first: 0, last: 0, part: part, approve: true),
        ];
        await _open(tester, studio.absences, Routes.sessionRoster, width: width);
        expect(find.byKey(const ValueKey('absence-away-m-dalia')), findsOneWidget);
        final spoken = [
          for (final id in ids) tester.getSemantics(find.byKey(ValueKey('absence-week-open-$id'))).label,
        ];
        expect(spoken.toSet(), hasLength(2));
        expect(spoken, everyElement(allOf(contains('Dalia'), contains('away'))));
        expect(_said(tester).where(_reasonWords.hasMatch), isEmpty);
        for (final id in ids) {
          await _tap(tester, 'absence-week-open-$id');
          expect(_router(tester).state.uri.toString(), Routes.absenceOf(id));
          _router(tester).pop();
          await _settle(tester);
        }
        expect(studio.absences.kindsRead, isEmpty);
      });

      testWidgets('the sessions without a teacher are a list of their own', (tester) async {
        final studio = _Studio(_planner);
        await studio.dalia(approve: true);
        await _open(tester, studio.absences, Routes.openSessions, width: width);
        expect(find.byKey(const ValueKey('touched-s-yoga')), findsOneWidget);
        expect(find.byKey(const ValueKey('touched-s-flow')), findsNothing);
        expect(find.text('Dalia · away'), findsOneWidget);
        expect(_said(tester).where(_reasonWords.hasMatch), isEmpty);
      });

      testWidgets('a colleague finds nobody away', (tester) async {
        final studio = _Studio(_colleague);
        await studio.dalia(first: 0, approve: true);
        await _open(tester, studio.absences, Routes.sessionRoster, width: width);
        expect(find.byKey(const ValueKey('absence-week')), findsNothing);
        expect(find.textContaining('Dalia'), findsNothing);
        expect(_said(tester).where(_reasonWords.hasMatch), isEmpty);
      });

      testWidgets('whoever decides reads the reason and the sessions before the answer', (tester) async {
        final studio = _Studio(_decider);
        final id = await studio.dalia();
        await _open(tester, studio.absences, Routes.absenceOf(id), width: width);
        expect(find.text('Reason: Sick'), findsOneWidget);
        expect(find.text('Waiting for an answer'), findsOneWidget);
        expect(find.byKey(const ValueKey('touched-s-yoga')), findsOneWidget);
        // the request alone takes no time, so nobody is asked for a teacher yet
        expect(find.text('Another teacher is there.'), findsOneWidget);
      });
    });
  }

  testWidgets('off, nothing is on a page and nothing is asked', (tester) async {
    final studio = _Studio(_dalia);
    await _open(tester, studio.absences, Routes.sessionRoster, without: const {WorkspaceFeature.memberAbsences});
    expect(find.byKey(const ValueKey('my-absences')), findsNothing);
    _router(tester).go(Routes.myAbsences);
    await _settle(tester);
    expect(find.byKey(const ValueKey('absence-ask')), findsNothing);
    expect(studio.absences.listReads, 0);
    expect(studio.absences.kindsRead, isEmpty);
  });

  testWidgets('without sessions the record stands in Me and no list of sessions is there', (tester) async {
    final studio = _Studio(_dalia);
    final id = await studio.dalia();
    await _open(tester, studio.absences, Routes.myAbsences, without: const {WorkspaceFeature.sessions});
    expect(find.byKey(const ValueKey('absence-report')), findsOneWidget);
    await _tap(tester, 'absence-open-$id');
    expect(find.text('Reason: Sick'), findsOneWidget);
    expect(find.byKey(const ValueKey('absence-sessions')), findsNothing);
    await _tap(tester, 'absence-withdraw-$id');
    await _tap(tester, 'absence-withdraw-send');
    expect(find.text('Withdrawn'), findsOneWidget);
  });

  testWidgets('time away is reached from the calendar in Me and from the own week', (tester) async {
    final studio = _Studio(_dalia);
    await _open(tester, studio.absences, '/me/calendar');
    await _tap(tester, 'me-calendar-absences');
    expect(find.byKey(const ValueKey('absence-report')), findsOneWidget);
    unawaited(_router(tester).push(Routes.sessionRoster));
    await _settle(tester);
    await _tap(tester, 'absence-ask');
    expect(find.byKey(const ValueKey('absence-kinds')), findsOneWidget);
  });

  testWidgets('a session of the own absence asks for a substitute; whoever plans opens the planner on its day', (tester) async {
    final studio = _Studio(_dalia);
    final id = await studio.dalia(approve: true);
    await _open(tester, studio.absences, Routes.absenceOf(id));
    await _tap(tester, 'touched-substitute-s-yoga');
    expect(find.byKey(const ValueKey('substitute-send')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    studio.reader = _planner;
    await _open(tester, studio.absences, Routes.absenceOf(id));
    expect(find.byKey(const ValueKey('touched-substitute-s-yoga')), findsNothing);
    await _tap(tester, 'touched-planner-s-yoga');
    expect(_router(tester).state.uri.toString(), Routes.calendarSessionsOn(_day(1)));
  });

  test('a request of time away leads whoever decides to that absence', () {
    final asked = _asked();
    expect(eventDestination(asked), Routes.absenceOf('a-1'));
  });

  test('one entry for the sessions without a teacher, gone with the last one settled', () async {
    final studio = _Studio(_planner);
    await studio.dalia(first: 2, last: 2);
    await studio.dalia(approve: true);
    studio.sessions.add(_session('s-later', 2));
    final lines = FutureProvider<List<Attention>>(openSessionsAttention.lines);
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(),
        memberAbsencePortProvider.overrideWithValue(studio.absences),
        enabledFeaturesSyncProvider.overrideWithValue(_features()),
        plansSessionsProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    container.listen(lines, (_, _) {});
    // neither the one with another teacher nor the one of a request nobody approved
    final entry = (await container.read(lines.future)).single;
    expect((entry.action, entry.count, entry.route), (AttentionAction.staffSessions, 1, Routes.openSessions));
    studio.sessions.removeWhere((s) => s.sessionId == 's-yoga');
    container
      ..invalidate(absenceSessionsProvider)
      ..invalidate(absencesProvider);
    expect(await container.read(lines.future), isEmpty);
  });
}
