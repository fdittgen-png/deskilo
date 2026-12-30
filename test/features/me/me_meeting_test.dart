// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M3 -- meetings in the person's calendar. A meeting has a title, ends after it starts within a week, starts from
// now on unless it keeps its times, links only to https, has at most fifty guests; a draft that breaks a rule is not
// sent. From the calendar the person sets a meeting with a guest; a guest accepts the meeting they open; its organiser
// calls it off after saying so. The Demo keeps them: a new time asks every guest again, a declined meeting leaves the
// guest's calendar.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_me_meetings.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/application/me_meeting_commands.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/domain/me_meeting.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/presentation/me_meeting_guests.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/board_finders.dart';
import '../../helpers/pump_app.dart';

final _now = DateTime(2026, 5, 13, 8);

MeMeetingDraft _draft({
  String title = 'Review',
  DateTime? starts,
  Duration length = const Duration(hours: 1),
  String link = '',
  List<String> guests = const [],
}) {
  final at = starts ?? _now.add(const Duration(hours: 2));
  return MeMeetingDraft(requestId: 'request-1', title: title, startsAt: at, endsAt: at.add(length), link: link, guests: guests);
}

class _Meetings implements MeMeetingRepository {
  _Meetings(this.meeting);

  MeMeeting meeting;
  final saved = <MeMeetingDraft>[];
  final answers = <MeMeetingAnswer>[];
  int cancelled = 0;

  /// The people offered; #5223 namesakes are set by a test.
  List<MeMeetingPerson> people = const [MeMeetingPerson(id: 'u-ana', name: 'Ana Weber')];

  @override
  Future<List<MeMeetingPerson>> invitable(String query) async =>
      [for (final p in people) if (p.name.toLowerCase().contains(query.toLowerCase())) p];

  @override
  Future<MeMeeting> read(String id) async => meeting;

  /// #4806 -- when set, the save is refused as the server refuses it.
  Exception? refuse;

  @override
  Future<MeMeetingSaveAnswer> save(MeMeetingDraft draft) async {
    if (refuse case final e?) throw e;
    saved.add(draft);
    return (id: 'm-new', revision: null, dropped: null);
  }

  @override
  Future<void> cancel(String id) async => cancelled++;

  @override
  Future<void> answer(String id, MeMeetingAnswer answer) async => answers.add(answer);
}

class _Calendar implements MeCalendarRepository {
  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async =>
      MeCalendarPage([
        MeCalendarItem(
          kind: MeCalendarKind.meeting,
          id: 'm-1',
          businessId: '',
          business: '',
          member: true,
          at: DateTime(2026, 5, 13, 10),
          until: DateTime(2026, 5, 13, 11),
          title: 'Coffee and planning',
          state: 'pending',
          key: 'meeting:m-1',
        ),
      ]);
}

MeMeeting _meeting({bool mine = false, List<MeMeetingPerson>? guests, DateTime? ends}) => MeMeeting(
  id: 'm-1',
  title: 'Coffee and planning',
  startsAt: DateTime(2026, 5, 13, 10),
  endsAt: ends ?? DateTime(2026, 5, 13, 11),
  mine: mine,
  organiser: mine ? 'Me' : 'Ana Weber',
  answer: mine ? null : MeMeetingAnswer.pending,
  guests: guests ?? const [MeMeetingPerson(id: '', name: 'Ben Koch')],
  otherGuests: 1,
);

/// The sheet opens, the change reaches the store, the screen reads it again.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _screen(WidgetTester tester, _Meetings meetings, {Size size = const Size(420, 1400)}) async {
  final router = GoRouter(
    initialLocation: '/me/calendar',
    routes: [GoRoute(path: '/me/calendar', builder: (_, _) => MeCalendarScreen(openBusiness: (_, _, _) async {}))],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    size: size,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
      meCalendarRepositoryProvider.overrideWithValue(_Calendar()),
      meMeetingRepositoryProvider.overrideWithValue(meetings),
    ],
  );
  await _settle(tester);
}

void main() {
  group('the rules a meeting keeps', () {
    test('a sound draft breaks none', () {
      expect(meMeetingProblems(_draft(link: 'https://meet.example/x'), now: _now), isEmpty);
    });

    test('each broken rule is named', () {
      expect(meMeetingProblems(_draft(title: '  '), now: _now), {MeMeetingProblem.title});
      expect(meMeetingProblems(_draft(length: Duration.zero), now: _now), {MeMeetingProblem.ends});
      expect(meMeetingProblems(_draft(length: const Duration(days: 8)), now: _now), {MeMeetingProblem.ends});
      expect(meMeetingProblems(_draft(link: 'http://meet.example'), now: _now), {MeMeetingProblem.link});
      expect(
        meMeetingProblems(_draft(guests: [for (var i = 0; i <= meMeetingMaxGuests; i++) 'u$i']), now: _now),
        {MeMeetingProblem.guests},
      );
    });

    test('a meeting is set from now on, unless it keeps its times', () {
      final past = _draft(starts: _now.subtract(const Duration(hours: 3)));
      expect(meMeetingProblems(past, now: _now), {MeMeetingProblem.starts});
      expect(meMeetingProblems(past, now: _now, keptTimes: true), isEmpty);
      expect(meMeetingProblems(_draft(starts: _now.subtract(const Duration(minutes: 30))), now: _now), isEmpty,
          reason: 'the server allows an hour of grace');
      expect(
        meMeetingProblems(_draft(starts: _now.subtract(const Duration(minutes: 50)), length: const Duration(minutes: 40)),
            now: _now),
        {MeMeetingProblem.starts},
        reason: 'nor is a meeting set that is already over',
      );
    });

    test('#4807 a link is an https address with a host and no space', () {
      for (final bad in ['https://', 'https://my room', 'meet.example/x', 'http://meet.example']) {
        expect(meMeetingProblems(_draft(link: bad), now: _now), {MeMeetingProblem.link}, reason: bad);
      }
      expect(meMeetingProblems(_draft(link: 'https://meet.example/room?id=1'), now: _now), isEmpty);
    });

    test('#4806 each refusal is its own outcome, never a "try again"', () async {
      final meetings = _Meetings(_meeting());
      final commands = MeMeetingCommands(meetings);
      Future<MeMeetingSaved> refused(String code, String details) async {
        meetings.refuse = PostgrestException(message: 'refused', code: code, details: details);
        return (await commands.save(_draft(), now: _now)).outcome;
      }

      expect(await refused(DkCode.dkn02, 'meeting_count'), MeMeetingSaved.tooMany);
      expect(await refused(DkCode.dkn02, 'meeting_past'), MeMeetingSaved.past);
      expect(await refused(DkCode.dkn04, 'meeting_not_found'), MeMeetingSaved.gone);
      expect(await refused(DkCode.dkn03, 'guest_unavailable'), MeMeetingSaved.guestUnavailable);
      expect(await refused('XX000', ''), MeMeetingSaved.failed);

      // #4806 -- a refusal of 1150 names the guest, and the cap has its own outcome
      meetings.refuse = const PostgrestException(
        message: 'refused',
        code: DkCode.dkn03,
        details: '{"reason": "guest_invitations_cap", "guest": "u-ana"}',
      );
      final cap = await commands.save(_draft(), now: _now);
      expect(cap.outcome, MeMeetingSaved.guestInvitationsCap);
      expect(cap.guest, 'u-ana');
      meetings.refuse = const PostgrestException(
        message: 'refused',
        code: DkCode.dkn03,
        details: '{"reason": "guest_unavailable", "guest": "u-ana"}',
      );
      expect((await commands.save(_draft(), now: _now)).guest, 'u-ana');
    });

    test('#4806 a saved meeting names the guests the server left out', () async {
      final meetings = _Meetings(
        _meeting(guests: const [MeMeetingPerson(id: 'u-ana', name: 'Ana')]),
      );
      final commands = MeMeetingCommands(meetings);
      final saved = await commands.save(_draft(guests: ['u-ana', 'u-gone']), now: _now);
      expect(saved.outcome, MeMeetingSaved.saved);
      expect(saved.dropped, ['u-gone'], reason: 'the meeting read back invites u-ana alone');
    });

    test('a draft that breaks a rule is not sent', () async {
      final meetings = _Meetings(_meeting());
      final commands = MeMeetingCommands(meetings);
      expect((await commands.save(_draft(title: ''), now: _now)).outcome, MeMeetingSaved.broken);
      expect(meetings.saved, isEmpty);
      expect((await commands.save(_draft(), now: _now)).outcome, MeMeetingSaved.saved);
    });
  });

  testWidgets('from the calendar the person sets a meeting with a guest', (tester) async {
    final meetings = _Meetings(_meeting());
    await _screen(tester, meetings);
    await tester.tap(find.byKey(const ValueKey('me-calendar-new-meeting')));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('me-meeting-title')), 'Project review');
    await tester.ensureVisible(find.byKey(const ValueKey('me-meeting-add-guests')));
    await tester.tap(find.byKey(const ValueKey('me-meeting-add-guests')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('me-meeting-invite-u-ana')));
    await _settle(tester);
    expect(find.byKey(const ValueKey('me-meeting-guest-u-ana')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('me-meeting-save')));
    await _settle(tester);
    final saved = meetings.saved.single;
    expect(saved.title, 'Project review');
    expect(saved.guests, ['u-ana']);
    expect(saved.endsAt.difference(saved.startsAt), const Duration(hours: 1));
    expect(saved.startsAt.isAfter(_now), isTrue);
    expect(find.byKey(const ValueKey('me-meeting-end-day')), findsNothing, reason: 'the sheet closed on save');
  });

  testWidgets('a name typed in the search for guests is asked for before it is lost; the meeting stays as it was', (
    tester,
  ) async {
    await _screen(tester, _Meetings(_meeting()));
    await tester.tap(find.byKey(const ValueKey('me-calendar-new-meeting')));
    await _settle(tester);
    await tester.enterText(find.byKey(const ValueKey('me-meeting-title')), 'Project review');
    await tester.ensureVisible(find.byKey(const ValueKey('me-meeting-add-guests')));
    await tester.tap(find.byKey(const ValueKey('me-meeting-add-guests')));
    await _settle(tester);
    final query = find.byKey(const ValueKey('me-meeting-guest-query'));
    final close = find.byKey(const ValueKey('me-meeting-guest-search-close'));
    await tester.enterText(query, 'Ana');
    await _settle(tester);
    await tester.tap(close);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-keep')));
    await _settle(tester);
    expect(find.descendant(of: query, matching: find.text('Ana')), findsOneWidget);

    await tester.tap(close);
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('unsaved-changes-discard')));
    await _settle(tester);
    expect(query, findsNothing);
    expect(find.text('Project review'), findsOneWidget, reason: 'the meeting being set is still open');
  });

  testWidgets('a guest opens the meeting and accepts it; the others are named only where they may be', (tester) async {
    final meetings = _Meetings(_meeting());
    await _screen(tester, meetings);
    await tester.tap(boardEntry('Coffee and planning'));
    await _settle(tester);
    expect(find.text('Organised by Ana Weber'), findsOneWidget);
    expect(find.text('Ben Koch'), findsOneWidget);
    expect(find.text('1 other guest'), findsOneWidget);
    expect(find.byKey(const ValueKey('me-meeting-call-off')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('me-meeting-accept')));
    await _settle(tester);
    expect(meetings.answers, [MeMeetingAnswer.accepted]);
  });

  testWidgets('a meeting says its day with the weekday, and its last day the same way where that is another one', (
    tester,
  ) async {
    const format = AppFormat(locale: 'en_US', currencyCode: 'EUR', timeZoneMode: TimeZoneMode.device);
    final ends = DateTime(2026, 5, 14, 1), noon = DateTime(2026, 5, 13, 12);
    for (final (last, until) in [
      (noon, format.time(noon)),
      (ends, 'Thu, May 14, 2026 ${format.time(ends)}'),
    ]) {
      await tester.pumpWidget(const SizedBox.shrink());
      await _screen(tester, _Meetings(_meeting(ends: last)));
      await tester.tap(boardEntry('Coffee and planning'));
      await _settle(tester);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('me-meeting')),
          matching: find.text('Wed, May 13, 2026\n${format.time(DateTime(2026, 5, 13, 10))} – $until'),
        ),
        findsOneWidget,
        reason: 'ends $last',
      );
    }
  });

  // #4921 S8 -- an invitation's keys: E accepts it, X declines it.
  testWidgets('a guest accepts with E and declines with X', (tester) async {
    final meetings = _Meetings(_meeting());
    await _screen(tester, meetings);
    await tester.tap(boardEntry('Coffee and planning'));
    await _settle(tester);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyE);
    await _settle(tester);
    expect(meetings.answers, [MeMeetingAnswer.accepted]);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyX);
    await _settle(tester);
    expect(meetings.answers, [MeMeetingAnswer.accepted, MeMeetingAnswer.declined]);
  });

  testWidgets('its organiser calls it off once they said so', (tester) async {
    final meetings = _Meetings(_meeting(mine: true));
    await _screen(tester, meetings);
    await tester.tap(boardEntry('Coffee and planning'));
    await _settle(tester);
    expect(find.byKey(const ValueKey('me-meeting-accept')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('me-meeting-call-off')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('me-meeting-call-off-keep')));
    await _settle(tester);
    expect(meetings.cancelled, 0);
    await tester.tap(find.byKey(const ValueKey('me-meeting-call-off')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('me-meeting-call-off-sure')));
    await _settle(tester);
    expect(meetings.cancelled, 1);
  });

  // #5223 -- two people of one name are told apart by the businesses shared with them, on the row and on the chip
  for (final width in [360.0, 1366.0]) {
    testWidgets('two namesakes are two people, told apart, chosen and taken away one by one ($width wide)', (tester) async {
      final meetings = _Meetings(_meeting())
        ..people = const [
          MeMeetingPerson(id: 'u-a1', name: 'Avery Cedar', spaces: ['Atelier Nord', 'Atelier Sud']),
          MeMeetingPerson(id: 'u-a2', name: 'Avery Cedar', spaces: ['Hudson Cooperative']),
        ];
      await _screen(tester, meetings, size: Size(width, 1400));
      await tester.tap(find.byKey(const ValueKey('me-calendar-new-meeting')));
      await _settle(tester);
      await tester.enterText(find.byKey(const ValueKey('me-meeting-title')), 'Review');

      Future<void> invite(String id) async {
        await tester.ensureVisible(find.byKey(const ValueKey('me-meeting-add-guests')));
        await tester.tap(find.byKey(const ValueKey('me-meeting-add-guests')));
        await _settle(tester);
        await tester.enterText(find.byKey(const ValueKey('me-meeting-guest-query')), 'Avery');
        await _settle(tester);
        await tester.tap(find.byKey(ValueKey('me-meeting-invite-$id')));
        await _settle(tester);
      }

      await tester.ensureVisible(find.byKey(const ValueKey('me-meeting-add-guests')));
      await tester.tap(find.byKey(const ValueKey('me-meeting-add-guests')));
      await _settle(tester);
      expect(find.text('Avery Cedar'), findsNWidgets(2), reason: 'each once, by account');
      expect(find.text('Atelier Nord, Atelier Sud'), findsOneWidget);
      expect(find.text('Hudson Cooperative'), findsOneWidget);
      final first = tester.getSemantics(find.descendant(
        of: find.byKey(const ValueKey('me-meeting-invite-u-a1')),
        matching: find.text('Avery Cedar'),
      ));
      expect(first.label, contains('Atelier Nord'), reason: 'read out, not only seen');
      await tester.tap(find.byKey(const ValueKey('me-meeting-guest-search-close')));
      await _settle(tester);

      await invite('u-a1');
      await invite('u-a2');
      expect(find.text('Avery Cedar · Atelier Nord'), findsOneWidget);
      expect(find.text('Avery Cedar · Hudson Cooperative'), findsOneWidget);

      // taken away and chosen again: the other keeps their chip
      await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('me-meeting-guest-u-a1')),
        matching: find.byIcon(Icons.clear),
      ));
      await _settle(tester);
      expect(find.byKey(const ValueKey('me-meeting-guest-u-a1')), findsNothing);
      expect(find.text('Avery Cedar'), findsOneWidget, reason: 'alone, the name is enough');
      await invite('u-a1');
      expect(find.byKey(const ValueKey('me-meeting-guest-u-a1')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('me-meeting-save')));
      await tester.tap(find.byKey(const ValueKey('me-meeting-save')));
      await _settle(tester);
      expect(meetings.saved.single.guests, unorderedEquals(['u-a1', 'u-a2']));
    });
  }

  test('#5223 a chip names the shared business only beside a namesake', () {
    const a = MeMeetingPerson(id: 'a', name: 'Avery Cedar', spaces: ['Nord']);
    const b = MeMeetingPerson(id: 'b', name: 'Avery Cedar', spaces: ['Sud']);
    const c = MeMeetingPerson(id: 'c', name: 'Blair Cedar');
    expect(meMeetingPersonLabel(a, among: const [a, c]), 'Avery Cedar');
    expect(meMeetingPersonLabel(a, among: const [a, b]), 'Avery Cedar · Nord');
    expect(meMeetingPersonLabel(c, among: const [a, b, c]), 'Blair Cedar');
  });

  group('the Demo keeps the meetings', () {
    test('a new time asks every guest again; a declined meeting leaves the calendar', () async {
      final demo = DemoMeMeetings(DemoFixture.build());
      final mine = await demo.read('demo-meeting-1');
      expect(mine.mine, isTrue);
      expect(mine.guests.single.answer, MeMeetingAnswer.accepted);
      await demo.save(MeMeetingDraft(
        requestId: 'request-1',
        id: mine.id,
        revision: mine.revision,
        title: mine.title,
        startsAt: mine.startsAt.add(const Duration(hours: 1)),
        endsAt: mine.endsAt.add(const Duration(hours: 1)),
        guests: [for (final g in mine.guests) g.id],
      ));
      expect((await demo.read(mine.id)).guests.single.answer, MeMeetingAnswer.pending);

      final from = mine.startsAt.subtract(const Duration(days: 1));
      final to = mine.startsAt.add(const Duration(days: 5));
      expect(demo.calendarMeetings(from, to).map((m) => m.id), containsAll(['demo-meeting-1', 'demo-meeting-2']));
      await demo.cancel(mine.id);
      await expectLater(demo.answer(mine.id, MeMeetingAnswer.accepted), throwsStateError);
      await demo.answer('demo-meeting-2', MeMeetingAnswer.declined);
      expect(demo.calendarMeetings(from, to).map((m) => m.id), isNot(contains('demo-meeting-2')));
    });

    test('only people the persona shares a house with can be invited', () async {
      final demo = DemoMeMeetings(DemoFixture.build());
      final people = await demo.invitable('');
      expect(people, isNotEmpty);
      // #5223 -- each person once, by account; namesakes each carry the businesses shared with them
      expect(people.map((p) => p.id).toSet(), hasLength(people.length));
      expect(people.every((p) => p.spaces.isNotEmpty), isTrue);
      expect(() => demo.save(_draft(guests: ['someone-else'])), throwsStateError);
    });
  });
}
