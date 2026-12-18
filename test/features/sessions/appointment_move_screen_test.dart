// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- moving an appointment: opened from Classes with the booking and its service, the page offers that service
// only; a move the server refuses (its free cancellation has ended) is said in words and books nothing new; picked
// again, the move is sent and the page closes.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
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
}
