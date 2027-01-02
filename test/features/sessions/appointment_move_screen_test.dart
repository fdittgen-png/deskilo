// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- moving an appointment: opened from Classes with the booking and its service, the page offers that service
// only; a move the server refuses (its free cancellation has ended) is said in words and books nothing new; picked
// again, the move is sent and the page closes. The page names the appointment with its old time and starts on the first
// open day with a free time; once booked, the page of the sessions stands on the day of the appointment.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/ui/board/app_board.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/class_offer.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

final _start = kTestNow.add(const Duration(days: 1)).toUtc();

class _Port implements AppointmentPort {
  final List<({String bookingId, DateTime startsAt})> moved = [];
  int booked = 0;

  @override
  Future<List<AppointmentService>> services(String workspaceId) async => const [
    AppointmentService(id: 'svc-massage', name: 'Massage', durationMinutes: 60),
    AppointmentService(
      id: 'svc-coaching',
      name: 'Coaching',
      durationMinutes: 30,
    ),
  ];

  @override
  Future<List<FreeTime>> freeTimes(
    String workspaceId, {
    required String serviceId,
    String? practitionerId,
    required DateTime day,
  }) async => [
    FreeTime(
      practitionerId: 'p-lea',
      startsAt: _start,
      endsAt: _start.add(const Duration(hours: 1)),
    ),
  ];

  @override
  Future<AppointmentAnswer> book(
    String workspaceId, {
    required String requestId,
    required String serviceId,
    String? practitionerId,
    required DateTime startsAt,
    required String memberId,
  }) async {
    booked++;
    throw StateError('moving books nothing');
  }

  /// The first move is refused as too late; the next one moves it.
  @override
  Future<AppointmentAnswer> reschedule(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    String? practitionerId,
    required DateTime startsAt,
  }) async {
    moved.add((bookingId: bookingId, startsAt: startsAt));
    if (moved.length == 1) {
      throw const PostgrestException(
        message: 'refused',
        code: DkCode.dko08,
        details: '{"reason": "too_late"}',
      );
    }
    return AppointmentAnswer(
      booking: const SessionBookingAnswer(
        bookingId: 'b-2',
        state: SessionBookingState.booked,
      ),
      sessionId: 's-2',
      practitionerId: 'p-lea',
      startsAt: startsAt,
      endsAt: startsAt.add(const Duration(hours: 1)),
    );
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

Finder _time() => find.byWidgetPredicate(
  (w) =>
      w.key is ValueKey<String> &&
      (w.key! as ValueKey<String>).value.startsWith('appointment-time-'),
);

Future<void> _pickAndConfirm(WidgetTester tester) async {
  await tester.tap(_time().first);
  await tester.pump();
  await tester.ensureVisible(_key('appointment-confirm'));
  await tester.tap(_key('appointment-confirm'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'a move refused is said and books nothing; picked again, the appointment moves',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final port = _Port();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
            appointmentPortProvider.overrideWithValue(port),
          ],
          child: const DeskiloApp(),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(
        GoRouter.of(tester.element(find.byType(Scaffold).first))
            .push('/sessions/appointment?move=b-1&service=svc-massage'),
      );
      await tester.pumpAndSettle();
      expect(_key('appointment-service-svc-massage'), findsOneWidget);
      expect(
        _key('appointment-service-svc-coaching'),
        findsNothing,
        reason: 'moving offers its own service only',
      );
      await tester.tap(_key('appointment-day-1'));
      await tester.pumpAndSettle();
      await _pickAndConfirm(tester);
      expect(port.moved.single.bookingId, 'b-1');
      expect(port.booked, 0, reason: 'moving books nothing new');
      expect(find.textContaining('can no longer be moved'), findsOneWidget);
      await _pickAndConfirm(tester);
      expect(port.moved, hasLength(2));
      expect(
        _key('appointment-confirm'),
        findsNothing,
        reason: 'moved: the page closes',
      );
    },
  );

  testWidgets('moving names the appointment and its time, and starts on the first day with a free time', (tester) async {
    final port = _LaterPort();
    await _open(tester, port, '/sessions/appointment?move=b-1&service=svc-massage');
    expect(tester.widget<Text>(_key('appointment-moving')).data, 'You are moving: Massage with Léa Moreau, Tue, May 19 12:00.');
    expect(_chosen(tester, 'appointment-day-2'), isTrue, reason: 'the first open day with a free time');
    expect(port.asked, [_dayAt(0), _dayAt(2)], reason: 'one read for each open day up to it; the closed day is not asked');
    expect(_key('appointment-anyone'), findsNothing, reason: 'one practitioner gives it');
    await _tapDay(tester, 1);
    expect(find.text('No free time that day. Try another day.'), findsOneWidget);
    await _tapDay(tester, 2);
    await _pickAndConfirm(tester);
    expect(find.text('Your appointment has moved. Its price follows it.'), findsOneWidget, reason: 'no deposit, no word on one');
  });

  testWidgets('booked from the page of the sessions, the page stands on the day of the appointment', (tester) async {
    await _open(tester, _LaterPort(), Routes.sessionBooking);
    await tester.tap(_key('appointment-open'));
    await tester.pumpAndSettle();
    await _tapDay(tester, 3);
    await _pickAndConfirm(tester);
    final board = find.byWidgetPredicate((w) => w is AppBoard<ClassOffer>).evaluate().last.widget as AppBoard<ClassOffer>;
    expect(board.controller.anchor, Day.fromDate(_dayAt(3)));
  });
}

/// The date [days] after today.
DateTime _dayAt(int days) => DateTime(kTestNow.year, kTestNow.month, kTestNow.day + days);

/// Picks the day [days] after today, which may stand beyond the edge.
Future<void> _tapDay(WidgetTester tester, int days) async {
  await tester.ensureVisible(_key('appointment-day-$days'));
  await tester.pumpAndSettle();
  await tester.tap(_key('appointment-day-$days'));
  await tester.pumpAndSettle();
}

/// Whether the chip [key] is chosen.
bool _chosen(WidgetTester tester, String key) => tester.widget<ChoiceChip>(_key(key)).selected;

/// Léa's massages: free at 10:00 from the day after tomorrow on; every day asked is noted.
class _LaterPort extends _Port {
  final List<DateTime> asked = [];

  @override
  Future<List<AppointmentService>> services(String workspaceId) async => const [
    AppointmentService(
      id: 'svc-massage',
      name: 'Massage',
      durationMinutes: 60,
      practitioners: [AppointmentPractitioner(id: 'p-lea', name: 'Léa Moreau')],
    ),
  ];

  @override
  Future<List<FreeTime>> freeTimes(
    String workspaceId, {
    required String serviceId,
    String? practitionerId,
    required DateTime day,
  }) async {
    asked.add(day);
    final at = DateTime.utc(day.year, day.month, day.day, 10);
    return [
      if (!day.isBefore(_dayAt(2)))
        FreeTime(practitionerId: 'p-lea', startsAt: at, endsAt: at.add(const Duration(hours: 1))),
    ];
  }

  @override
  Future<AppointmentAnswer> book(
    String workspaceId, {
    required String requestId,
    required String serviceId,
    String? practitionerId,
    required DateTime startsAt,
    required String memberId,
  }) async => _answer(startsAt);

  @override
  Future<AppointmentAnswer> reschedule(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    String? practitionerId,
    required DateTime startsAt,
  }) async => _answer(startsAt);

  /// Done, without a deposit.
  AppointmentAnswer _answer(DateTime startsAt) => AppointmentAnswer(
    booking: const SessionBookingAnswer(bookingId: 'b-2', state: SessionBookingState.booked),
    sessionId: 's-2',
    practitionerId: 'p-lea',
    startsAt: startsAt,
    endsAt: startsAt.add(const Duration(hours: 1)),
  );
}

/// The app at [location] on a phone, in a business closed tomorrow where the person has the massage b-1 in six days.
Future<ProviderContainer> _open(WidgetTester tester, _Port port, String location) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final old = _dayAt(6), at = DateTime.utc(old.year, old.month, old.day, 10);
  final session = BookableSession(
    id: 's-1',
    serviceName: 'Massage',
    startsAt: at,
    endsAt: at.add(const Duration(hours: 1)),
    capacity: 1,
    taken: 1,
    practitionerId: 'p-lea',
    serviceId: 'svc-massage',
    appointment: true,
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
        appointmentPortProvider.overrideWithValue(port),
        upcomingSessionsProvider.overrideWith((ref, _) async => [session]),
        memberSessionBookingsProvider.overrideWith(
          (ref, _) async => const [MySessionBooking(id: 'b-1', sessionId: 's-1', state: SessionBookingState.booked)],
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  await app.read(workspaceRepositoryProvider).setOpenWeekdays('ws-1', [
    for (var day = 1; day <= 7; day++)
      if (day != _dayAt(1).weekday) day,
  ]);
  app.invalidate(workspaceContextProvider);
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(location));
  await tester.pumpAndSettle();
  return app;
}
