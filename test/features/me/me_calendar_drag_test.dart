// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The person's own meetings on their calendar: one is carried to another day or made longer and Undo takes it back, one
// they are only invited to and a date of a business stay where they are, a free time drawn on sets a new meeting there,
// and one called off or not answered yet says so.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/shortcuts/app_shortcuts.dart';
import 'package:deskilo/core/shortcuts/shortcut_scope.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/domain/me_meeting.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/board_finders.dart';
import '../../helpers/pump_app.dart';

const _desk = Size(1440, 900);

/// Wednesday 13 May 2026, 08:00.
final _now = DateTime(2026, 5, 13, 8);

MeCalendarItem _item(String id, MeCalendarKind kind, int day, int hour, {String state = '', String business = ''}) =>
    MeCalendarItem(
      kind: kind,
      id: id,
      businessId: business.isEmpty ? '' : 'ws-1',
      business: business,
      member: true,
      at: DateTime(2026, 5, day, hour),
      until: DateTime(2026, 5, day, hour + 1),
      title: id,
      state: state,
      key: '${kind.wire}:$id',
    );

class _Calendar implements MeCalendarRepository {
  _Calendar(this.meetings);

  final _Meetings meetings;
  int reads = 0;

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async {
    reads++;
    final planning = _item('Planning', MeCalendarKind.meeting, 13, 10, state: 'organiser');
    final moved = meetings.saved.lastOrNull;
    return MeCalendarPage([
      _item('Desk 4', MeCalendarKind.booking, 13, 9, business: 'Atelier'),
      if (moved == null)
        planning
      else
        MeCalendarItem(
          kind: planning.kind,
          id: planning.id,
          businessId: '',
          business: '',
          member: true,
          at: moved.startsAt,
          until: moved.endsAt,
          title: 'Planning',
          state: 'organiser',
          key: planning.key,
        ),
      _item('Invited', MeCalendarKind.meeting, 13, 14, state: 'pending'),
      _item('Off', MeCalendarKind.meeting, 14, 9, state: 'cancelled'),
    ]);
  }
}

class _Meetings implements MeMeetingRepository {
  final saved = <MeMeetingDraft>[];

  /// Another device changes the meeting between the read and the save.
  bool changedMeanwhile = false;

  @override
  Future<MeMeeting> read(String id) async => MeMeeting(
    id: id,
    title: 'Planning',
    startsAt: DateTime(2026, 5, 13, 10),
    endsAt: DateTime(2026, 5, 13, 11),
    mine: true,
    organiser: 'Me',
    guests: const [MeMeetingPerson(id: 'u-ana', name: 'Ana Weber')],
  );

  @override
  Future<MeMeetingSaveAnswer> save(MeMeetingDraft draft) async {
    if (changedMeanwhile) throw const PostgrestException(message: 'changed', code: DkCode.dk409);
    saved.add(draft);
    return (id: draft.id ?? 'm-new', revision: null, dropped: null);
  }

  @override
  Future<List<MeMeetingPerson>> invitable(String query) async => const [];

  @override
  Future<void> cancel(String id) async {}

  @override
  Future<void> answer(String id, MeMeetingAnswer answer) async {}
}

Future<_Meetings> _pump(WidgetTester tester, {_Calendar? calendar}) async {
  final meetings = calendar?.meetings ?? _Meetings();
  final router = GoRouter(
    initialLocation: '/me/calendar',
    routes: [GoRoute(path: '/me/calendar', builder: (_, _) => MeCalendarScreen(openBusiness: (_, _, _) async {}))],
  );
  await pumpApp(
    tester,
    null,
    router: router,
    size: _desk,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
      meCalendarRepositoryProvider.overrideWithValue(calendar ?? _Calendar(meetings)),
      meMeetingRepositoryProvider.overrideWithValue(meetings),
    ],
  );
  await tester.pumpAndSettle();
  return meetings;
}

/// The width of a day of the week.
double _day(WidgetTester tester) =>
    (tester.getSize(find.byType(ScheduleBoard<MeCalendarItem>)).width - const BoardLook().gutter) / 7;

void main() {
  testWidgets('my meeting carried to Friday keeps its times and guests; Undo takes it back', (tester) async {
    final meetings = await _pump(tester);
    await carry(tester, boardEntry('Planning'), Offset(2 * _day(tester), 0));
    expect(meetings.saved, hasLength(1));
    expect((meetings.saved.single.startsAt, meetings.saved.single.endsAt), (
      DateTime(2026, 5, 15, 10),
      DateTime(2026, 5, 15, 11),
    ));
    expect(meetings.saved.single.guests, ['u-ana']);
    expect(find.textContaining('Now Fri, May 15'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(meetings.saved.last.startsAt, DateTime(2026, 5, 13, 10));
  });

  testWidgets('a meeting changed on another device meanwhile stays, says so, and the calendar is read again', (
    tester,
  ) async {
    final calendar = _Calendar(_Meetings()..changedMeanwhile = true);
    await _pump(tester, calendar: calendar);
    final before = calendar.reads;
    await carry(tester, boardEntry('Planning'), Offset(2 * _day(tester), 0));
    expect(find.textContaining('This meeting was changed on another device'), findsOneWidget);
    expect(calendar.reads, greaterThan(before));
    expect(calendar.meetings.saved, isEmpty);
  });

  testWidgets('a date that is not mine to move stays, and nothing goes into the past', (tester) async {
    final meetings = await _pump(tester);
    for (final title in ['Desk 4', 'Invited']) {
      await carry(tester, boardEntry(title), Offset(_day(tester), 0));
    }
    await carry(tester, boardEntry('Planning'), Offset(-_day(tester), 0));
    expect(find.text('This time is over'), findsOneWidget);
    expect(meetings.saved, isEmpty);
  });

  testWidgets('one not answered yet and one called off say so', (tester) async {
    await _pump(tester);
    expect(boardEntryWords(tester, 'Invited'), endsWith('Not confirmed yet'));
    expect(boardEntryWords(tester, 'Off'), endsWith('Cancelled'));
  });

  testWidgets('a free time tapped opens a new meeting there; N opens one on the day shown', (tester) async {
    await _pump(tester);
    final planning = tester.getCenter(boardEntry('Planning').first);
    // Friday at the same hour
    await tester.tapAt(planning + Offset(2 * _day(tester), 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('me-meeting-save')), findsOneWidget);
    expect(find.textContaining('10:'), findsWidgets);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    tester.widget<ShortcutScope>(find.byType(ShortcutScope)).handlers[AppShortcutId.newRecord]!();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('me-meeting-save')), findsOneWidget);
  });
}
