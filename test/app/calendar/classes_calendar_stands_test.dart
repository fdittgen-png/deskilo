// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar of classes before its reads have answered: the days and their hours stand in the first frame and do not move
// when the answers come; what is not read yet is never called empty and nothing is planned on it; what was read stays while
// it is read again, until the server refuses it; a read that fails is said above the board and is the only one asked again.
import 'dart:async';

import 'package:deskilo/app/calendar/business_calendar_page.dart';
import 'package:deskilo/app/calendar/class_entries.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/core/ui/loading_view.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/providers/session_plan_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/sessions/providers/session_room_reservation_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show workspaceContextProvider;
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/board_finders.dart';
import '../../helpers/screens/business_calendar.dart';

final _en = AppLocalizationsEn();
const _slow = Duration(seconds: 10);
const _wide = Size(1280, 900), _phone = Size(390, 844);
const _views = ['view=day', 'view=week', 'view=month', 'view=week&mode=resources'];

final _class = PlannedSession(
  id: 'yoga@2026-05-19',
  serviceId: 'yoga',
  serviceName: 'Yoga',
  practitionerId: 'ana',
  roomId: 'studio',
  capacity: 8,
  startsAt: DateTime.utc(2026, 5, 19, 8),
  endsAt: DateTime.utc(2026, 5, 19, 9),
);

/// The server's refusal of a read.
const _refused = PostgrestException(message: 'permission denied', code: PgCode.insufficientPrivilege);

/// The reads of the page: each answers after a while, fails with [error] while its name is in [failing], and is counted.
class _Reads {
  final failing = <String>{};
  Object error = StateError('no answer');
  final calls = <String, int>{};

  Future<T> call<T>(Ref ref, String name, T value) async {
    ref.watch(_touched);
    calls.update(name, (n) => n + 1, ifAbsent: () => 1);
    await Future<void>.delayed(_slow);
    if (failing.contains(name)) Error.throwWithStackTrace(error, StackTrace.current);
    return value;
  }
}

/// Something every read watches: a new value makes each of them run again.
class _Touched extends Notifier<int> {
  @override
  int build() => 0;

  void touch() => state++;
}

final _touched = NotifierProvider<_Touched, int>(_Touched.new);

/// Goes to the classes in [view] with [reads], and stops at their first frame.
Future<ProviderContainer> _open(WidgetTester tester, _Reads reads, Size size, String view) async {
  await pumpBusinessCalendar(
    tester,
    size: size,
    query: '?board=mine',
    flags: const {'sessions': true},
    overrides: [
      sessionPlanWeekProvider.overrideWith((ref, _) => reads(ref, 'sessions', [_class])),
      sessionRoomsProvider.overrideWith(
        (ref, _) => reads(ref, 'rooms', const [
          SessionRoom(id: 'studio', name: 'Studio', capacity: 14),
          SessionRoom(id: 'hall', name: 'Hall', capacity: 40),
        ]),
      ),
      sessionPractitionersProvider.overrideWith(
        (ref, _) => reads(ref, 'practitioners', const [SessionPractitioner(id: 'ana', displayName: 'Ana')]),
      ),
      sessionTimetableProvider.overrideWith((ref, _) => reads(ref, 'timetable', const <TimetableEntry>[])),
      sessionPlanDraftProvider.overrideWith((ref, _) => reads<SessionChangeSet?>(ref, 'draft', null)),
      sessionRoomHoldsProvider.overrideWith((ref, _) => reads(ref, 'holds', const <RoomHold>[])),
      roomBookedSpansProvider.overrideWith((ref, _) async => const []),
    ],
  );
  final page = tester.element(find.byType(BusinessCalendarPage));
  GoRouter.of(page).go('/calendar?board=sessions&$view&day=2026-05-19');
  await tester.pump();
  await tester.pump();
  return ProviderScope.containerOf(tester.element(find.byType(BusinessCalendarPage)));
}

/// Lets every read answer.
Future<void> _answer(WidgetTester tester) async {
  await tester.pump(_slow);
  await tester.pumpAndSettle();
}

final _board = find.byType(ScheduleBoard<ClassEntry>);

/// The hours of the board, where it draws any.
final _hours = find.descendant(
  of: _board,
  matching: find.byWidgetPredicate((w) => w is Text && RegExp(r'^\d\d:00$').hasMatch(w.data ?? '')),
);

/// The day of the class among the days of the board.
final _day = find.descendant(of: _board, matching: find.text('19'));

/// Nothing on the page claims that there is nothing.
void _claimsNothing() {
  expect(find.text(_en.meCalendarEmpty), findsNothing);
  expect(find.bySemanticsLabel(RegExp(r'(^|\D)0 entries')), findsNothing);
}

void main() {
  for (final size in [_wide, _phone]) {
    for (final view in _views) {
      testWidgets('at ${size.width.round()} $view stands in the first frame, and the answers move nothing', (
        tester,
      ) async {
        await _open(tester, _Reads(), size, view);
        final board = tester.widget<ScheduleBoard<ClassEntry>>(_board);
        expect((board.complete, board.options.creates), (false, false), reason: 'nothing is planned before it is read');
        _claimsNothing();
        final amongHours = view == 'view=day' || view == 'view=week';
        if (amongHours) expect(_hours, findsAtLeastNWidgets(5), reason: 'the hours need no read');
        // a phone's days need the room beside the names of the rows: these take what they need once they are known
        final closesUp = size == _phone && view.contains('resources');
        Offset at(Finder what) => closesUp ? Offset(0, tester.getTopLeft(what).dy) : tester.getTopLeft(what);
        final stands = [if (amongHours) _hours.first, if (_day.evaluate().isNotEmpty) _day.first];
        final before = [for (final what in stands) at(what)];
        await _answer(tester);
        expect([for (final what in stands) at(what)], before);
        expect(boardEntry('Yoga'), findsWidgets);
        expect(tester.widget<ScheduleBoard<ClassEntry>>(_board).complete, isTrue);
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('a list says that it is on its way', (tester) async {
    await _open(tester, _Reads(), _phone, 'view=week&mode=list');
    expect(find.byType(LoadingView), findsOneWidget);
    _claimsNothing();
    await _answer(tester);
    expect(find.byType(LoadingView), findsNothing);
    expect(boardEntry('Yoga'), findsOneWidget);
  });

  for (final (size, view) in [
    (_wide, 'view=week'),
    (_wide, 'view=month'),
    (_phone, 'view=day'),
    (_phone, 'view=month'),
  ]) {
    final where = 'at ${size.width.round()} $view';

    testWidgets('$where keeps what was read while it is read again', (tester) async {
      final reads = _Reads(), container = await _open(tester, reads, size, view);
      await _answer(tester);
      container.read(_touched.notifier).touch();
      await tester.pump();
      expect(reads.calls['sessions'], 2);
      expect(boardEntry('Yoga'), findsWidgets, reason: 'a read that something else set off');
      await _answer(tester);
      container.invalidate(workspaceContextProvider);
      await tester.pump();
      expect(boardEntry('Yoga'), findsWidgets, reason: 'the business read again');
      await _answer(tester);
    });

    testWidgets('$where lets go of what the server refuses, until it is given again', (tester) async {
      final reads = _Reads(), container = await _open(tester, reads, size, view);
      await _answer(tester);
      Future<void> readAgain(Object error) async {
        reads.error = error;
        container.read(_touched.notifier).touch();
        await _answer(tester);
      }

      reads.failing.add('sessions');
      await readAgain(TimeoutException('no answer'));
      expect(boardEntry('Yoga'), findsWidgets, reason: 'no answer takes nothing away');
      expect(find.text(_en.readStateTooLong), findsOneWidget);
      await readAgain(_refused);
      expect(boardEntry('Yoga'), findsNothing, reason: 'the access is gone, and the classes with it');
      expect(find.text(_en.readStateDenied), findsOneWidget);
      expect(_board, findsOneWidget);
      _claimsNothing();
      await readAgain(TimeoutException('no answer'));
      expect(boardEntry('Yoga'), findsNothing, reason: 'a read without an answer does not give the access back');
      reads.failing.clear();
      await readAgain(_refused);
      expect(boardEntry('Yoga'), findsWidgets, reason: 'the server gave it again');
    });

    testWidgets('$where keeps its frame when one read fails, and asks that one again', (tester) async {
      final reads = _Reads()..failing.add('sessions');
      await _open(tester, reads, size, view);
      await _answer(tester);
      expect(_board, findsOneWidget);
      expect(find.byType(ReadFailureBanner), findsOneWidget);
      _claimsNothing();
      reads.failing.clear();
      await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
      await _answer(tester);
      expect(find.byType(ReadFailureBanner), findsNothing);
      expect(boardEntry('Yoga'), findsWidgets);
      expect((reads.calls['sessions'], reads.calls['rooms']), (2, 1), reason: 'only the read that failed runs again');
    });
  }
}
