// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The planner before its reads have answered: the days, the hours and the columns stand in the first frame and nothing
// moves when the answers come; what is not read yet is never called empty and cannot be edited; what was read stays
// while it is read again; a read that fails says so and leaves the rest of the page.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_plan.dart';
import 'package:deskilo/features/sessions/providers/session_plan_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/desk_calendar.dart' show routerOf;

final _en = AppLocalizationsEn();
const _day = '2026-12-09';
const _slow = Duration(seconds: 10);
const _wide = Size(1440, 900);
const _phone = Size(390, 844);
const _views = ['week', 'day', 'month', 'agenda'];

final _class = PlannedSession(
  id: 's1',
  serviceId: 'yoga',
  serviceName: 'Yoga',
  practitionerId: 'p1',
  roomId: 'a',
  capacity: 8,
  startsAt: DateTime.utc(2026, 12, 9, 10),
  endsAt: DateTime.utc(2026, 12, 9, 11),
);

/// The server's refusal of a read.
const _refused = PostgrestException(message: 'permission denied', code: PgCode.insufficientPrivilege);

/// The planner's reads: each answers after [wait], fails with [error] while its name is in [failing], and is counted.
class _Reads {
  Duration wait = _slow;
  final Set<String> failing = {};
  Object error = StateError('no answer');
  final Map<String, int> calls = {};

  Future<T> call<T>(String name, T value) async {
    calls.update(name, (n) => n + 1, ifAbsent: () => 1);
    await Future<void>.delayed(wait);
    if (failing.contains(name)) Error.throwWithStackTrace(error, StackTrace.current);
    return value;
  }
}

/// Something every read of the planner watches: a new value makes each of them run again.
class _Touched extends Notifier<int> {
  @override
  int build() => 0;

  void touch() => state++;
}

final _touched = NotifierProvider<_Touched, int>(_Touched.new);

/// Opens the planner in [view] with [reads] and stops at its first frame.
Future<ProviderContainer> _open(WidgetTester tester, _Reads reads, Size size, String view) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.sessionRoomReservations),
        ),
        myPermissionsProvider.overrideWithValue(WorkspacePermission.values.toSet()),
        sessionPlanWeekProvider.overrideWith((ref, _) {
          ref.watch(_touched);
          return reads('sessions', [_class]);
        }),
        sessionRoomsProvider.overrideWith((ref, _) {
          ref.watch(_touched);
          return reads('rooms', const [
            SessionRoom(id: 'a', name: 'Studio A', kind: 'Studio', capacity: 12),
            SessionRoom(id: 'b', name: 'Studio B', kind: 'Studio', capacity: 12),
          ]);
        }),
        sessionPractitionersProvider.overrideWith((ref, _) {
          ref.watch(_touched);
          return reads('practitioners', const [SessionPractitioner(id: 'p1', displayName: 'Ana')]);
        }),
        sessionTimetableProvider.overrideWith((ref, _) => reads('entries', const <TimetableEntry>[])),
        sessionPlanDraftProvider.overrideWith((ref, _) => reads<SessionChangeSet?>('draft', null)),
        roomBookedSpansProvider.overrideWith((ref, _) async => const []),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  routerOf(tester).go('/calendar?board=sessions&view=$view&day=$_day');
  await tester.pump();
  await tester.pump();
  return ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
}

/// Lets every read answer.
Future<void> _answer(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(_slow);
  }
  await tester.pumpAndSettle();
}

/// The hours down the side of the grid.
final _hours = find.byWidgetPredicate((w) => w is Text && RegExp(r'^\d{1,2}:\d\d(\s?[AP]M)?$').hasMatch(w.data ?? ''));

/// The first day drawn by [view] on a window of [size].
Finder _firstDay(Size size, String view) => switch ((size.width >= 840, view)) {
  (true, 'week') => find.byKey(const ValueKey('planner-day-2026-12-7')),
  (true, 'day') => find.byKey(const ValueKey('planner-day-2026-12-9')),
  (true, 'month') => find.byKey(const ValueKey('planner-month-2026-12-1')),
  (false, 'week') => find.byKey(const ValueKey('calendar-week-2026-12-7')),
  (false, 'day') => find.byKey(const ValueKey('planner-day-label')),
  (false, 'month') => find.byKey(const ValueKey('calendar-cell-2026-12-01')),
  _ => find.byKey(const ValueKey('planner-agenda-2026-12-7')),
};

/// Nothing on the page claims that there is nothing.
void _claimsNothing() {
  for (final empty in [_en.sessionPlannerEmpty, _en.sessionPlannerDayEmpty, _en.calendarNothingHere, _en.sessionTimetableDayCount(0)]) {
    expect(find.text(empty), findsNothing);
  }
}

void main() {
  for (final size in [_wide, _phone]) {
    for (final view in _views) {
      testWidgets('at ${size.width.round()} the $view stands in the first frame, before any answer', (tester) async {
        await _open(tester, _Reads(), size, view);
        expect(_firstDay(size, view), findsOneWidget);
        if (size == _wide && (view == 'week' || view == 'day')) {
          expect(_hours, findsAtLeastNWidgets(5), reason: 'the hours need no read');
          expect(find.byType(DragTarget<PlannedSession>), findsNothing, reason: 'nothing to edit before it is read');
        }
        _claimsNothing();
        await _answer(tester);
        // the month of a phone marks its days and names no class
        if (size == _wide || view != 'month') expect(find.textContaining('Yoga'), findsWidgets);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final size in [_phone, const Size(768, 1024), _wide]) {
    for (final view in _views) {
      testWidgets('at ${size.width.round()} the $view does not move when the answers come', (tester) async {
        await _open(tester, _Reads(), size, view);
        final day = tester.getTopLeft(_firstDay(size, view));
        final grid = size == _wide && (view == 'week' || view == 'day');
        final hour = grid ? tester.getTopLeft(_hours.first) : null;
        final row = size != _wide && view == 'day'
            ? tester.getTopLeft(find.byKey(const ValueKey('planner-day-waiting-0')))
            : null;
        await _answer(tester);
        expect(tester.getTopLeft(_firstDay(size, view)), day);
        if (hour != null) expect(tester.getTopLeft(_hours.first), hour);
        if (row != null) expect(tester.getTopLeft(find.byKey(const ValueKey('planner-day-session-s1'))), row);
      });
    }
  }

  for (final (size, view) in [(_wide, 'week'), (_wide, 'month'), (_phone, 'day'), (_phone, 'week')]) {
    testWidgets('at ${size.width.round()} the $view keeps what was read while it is read again', (tester) async {
      final reads = _Reads();
      final container = await _open(tester, reads, size, view);
      await _answer(tester);
      container.read(_touched.notifier).touch();
      await tester.pump();
      expect(reads.calls['sessions'], 2);
      expect(find.textContaining('Yoga'), findsWidgets, reason: 'a read that something else set off');
      await _answer(tester);
      container.invalidate(workspaceContextProvider);
      await tester.pump();
      expect(find.textContaining('Yoga'), findsWidgets, reason: 'the business read again');
      await _answer(tester);
    });

    testWidgets('at ${size.width.round()} the $view lets go of what was read when it is refused the second time', (tester) async {
      final reads = _Reads();
      final container = await _open(tester, reads, size, view);
      await _answer(tester);
      expect(find.textContaining('Yoga'), findsWidgets);
      reads
        ..error = _refused
        ..failing.add('sessions');
      container.read(_touched.notifier).touch();
      await _answer(tester);
      expect(find.textContaining('Yoga'), findsNothing, reason: 'the access is gone, and the classes with it');
      expect(find.text(_en.readStateDenied), findsOneWidget);
      expect(_firstDay(size, view), findsOneWidget);
      _claimsNothing();
      reads.error = TimeoutException('no answer');
      container.read(_touched.notifier).touch();
      await _answer(tester);
      expect(find.textContaining('Yoga'), findsNothing, reason: 'a read without an answer does not give the access back');
      expect(find.text(_en.readStateTooLong), findsOneWidget);
      reads.failing.clear();
      container.read(_touched.notifier).touch();
      await _answer(tester);
      expect(find.textContaining('Yoga'), findsWidgets, reason: 'the server gave it again');
    });

    testWidgets('at ${size.width.round()} the $view keeps what was read when the second read runs out of time', (tester) async {
      final reads = _Reads();
      final container = await _open(tester, reads, size, view);
      await _answer(tester);
      reads
        ..error = TimeoutException('no answer')
        ..failing.add('sessions');
      container.read(_touched.notifier).touch();
      await _answer(tester);
      expect(find.textContaining('Yoga'), findsWidgets);
      expect(find.text(_en.readStateTooLong), findsOneWidget);
    });

    testWidgets('at ${size.width.round()} the $view keeps its frame when one read fails, and asks that one again', (tester) async {
      final reads = _Reads()..failing.add('sessions');
      await _open(tester, reads, size, view);
      await _answer(tester);
      expect(_firstDay(size, view), findsOneWidget);
      expect(find.byType(ReadFailureBanner), findsOneWidget);
      _claimsNothing();
      reads.failing.clear();
      await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
      await _answer(tester);
      expect(find.byType(ReadFailureBanner), findsNothing);
      expect(find.textContaining('Yoga'), findsWidgets);
      expect(reads.calls['sessions'], 2);
      expect(reads.calls['rooms'], 1, reason: 'only the read that failed runs again');
    });
  }
}
