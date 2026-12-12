// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S3b -- at the desk, one of the person's meetings is carried to another day (Undo takes it back), a date of a
// business stays where it is, the empty end of a day sets a new meeting there, and N sets one on the day shown.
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

import '../../helpers/pump_app.dart';

const _desk = Size(1440, 900);
final _now = DateTime(2026, 5, 13, 8);

MeCalendarItem _item(String id, MeCalendarKind kind, DateTime at, {String ws = '', String business = ''}) =>
    MeCalendarItem(
      kind: kind,
      id: id,
      businessId: ws,
      business: business,
      member: true,
      at: at,
      title: id,
      key: '${kind.wire}:$id',
    );

final _meeting = _item('m-1', MeCalendarKind.meeting, DateTime(2026, 5, 13, 10));
final _booking = _item('b-1', MeCalendarKind.booking, DateTime(2026, 5, 13, 9), ws: 'ws-1', business: 'Atelier');

class _Calendar implements MeCalendarRepository {
  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async =>
      MeCalendarPage(after == null ? [_booking, _meeting] : const []);
}

class _Meetings implements MeMeetingRepository {
  _Meetings({required this.mine});

  final bool mine;
  final saved = <MeMeetingDraft>[];

  @override
  Future<MeMeeting> read(String id) async => MeMeeting(
        id: id,
        title: 'Planning',
        startsAt: saved.isEmpty ? DateTime(2026, 5, 13, 10) : saved.last.startsAt,
        endsAt: saved.isEmpty ? DateTime(2026, 5, 13, 11) : saved.last.endsAt,
        mine: mine,
        organiser: 'Me',
        guests: const [MeMeetingPerson(id: 'u-ana', name: 'Ana Weber')],
      );

  @override
  Future<String> save(MeMeetingDraft draft) async {
    saved.add(draft);
    return draft.id ?? 'm-new';
  }

  @override
  Future<List<MeMeetingPerson>> invitable(String query) async => const [];

  @override
  Future<void> cancel(String id) async {}

  @override
  Future<void> answer(String id, MeMeetingAnswer answer) async {}
}

Future<_Meetings> _pump(WidgetTester tester, {bool mine = true}) async {
  final meetings = _Meetings(mine: mine);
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
      clockProvider.overrideWithValue(FixedClock(_now)),
      meCalendarRepositoryProvider.overrideWithValue(_Calendar()),
      meMeetingRepositoryProvider.overrideWithValue(meetings),
    ],
  );
  await tester.pumpAndSettle();
  return meetings;
}

Finder _chip(MeCalendarItem i) => find.byKey(ValueKey('me-calendar-desk-item-${i.key}'));

/// Carries [what] onto the day [isoDay] of the week.
Future<void> _carry(WidgetTester tester, Finder what, String isoDay) async {
  final gesture = await tester.startGesture(tester.getCenter(what.first));
  await gesture.moveBy(const Offset(20, 0));
  await tester.pump();
  await gesture.moveTo(tester.getCenter(find.byKey(ValueKey('me-calendar-drop-$isoDay'))));
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('my meeting carried to Friday keeps its times and guests; Undo takes it back', (tester) async {
    final meetings = await _pump(tester);
    await _carry(tester, _chip(_meeting), '2026-05-15');
    expect(meetings.saved, hasLength(1));
    expect(meetings.saved.single.startsAt, DateTime(2026, 5, 15, 10));
    expect(meetings.saved.single.endsAt, DateTime(2026, 5, 15, 11));
    expect(meetings.saved.single.guests, ['u-ana']);
    expect(find.textContaining('Moved to'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('me-calendar-move-undo')));
    await tester.pumpAndSettle();
    expect(meetings.saved, hasLength(2));
    expect(meetings.saved.last.startsAt, DateTime(2026, 5, 13, 10));
  });

  testWidgets('a meeting the person is only invited to is not moved, and says who can', (tester) async {
    final meetings = await _pump(tester, mine: false);
    await _carry(tester, _chip(_meeting), '2026-05-15');
    expect(meetings.saved, isEmpty);
    expect(find.text('Only its organiser can move this meeting'), findsOneWidget);
  });

  testWidgets("a business's date stays where it is", (tester) async {
    final meetings = await _pump(tester);
    await _carry(tester, _chip(_booking), '2026-05-15');
    expect(meetings.saved, isEmpty);
    expect(find.textContaining('Moved to'), findsNothing);
  });

  testWidgets('the empty end of a day sets a new meeting that day; N sets one on the day shown', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('me-calendar-draw-2026-05-14')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('me-meeting-save')), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    // N is the page's New: the calendar's handler for it sets a meeting
    tester.widget<ShortcutScope>(find.byType(ShortcutScope)).handlers[AppShortcutId.newRecord]!();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('me-meeting-save')), findsOneWidget);
  });
}
