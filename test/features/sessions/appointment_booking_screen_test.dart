// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- booking an appointment from Classes: a service, a practitioner or anyone, a day and a free time, then Book. A
// time taken meanwhile is refused, and the next free times the server names are offered at once; picking one and
// booking it books. Classes shows the way only while the appointments are on.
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
final _later = _start.add(const Duration(hours: 2));

class _Port implements AppointmentPort {
  final List<({String? practitionerId, DateTime startsAt})> asked = [];

  /// The bookings moved, with the time each was moved to.
  final List<({String bookingId, DateTime startsAt})> moved = [];

  @override
  Future<List<AppointmentService>> services(String workspaceId) async => const [
    AppointmentService(
      id: 'svc-massage',
      name: 'Massage',
      durationMinutes: 60,
      practitioners: [AppointmentPractitioner(id: 'p-lea', name: 'Léa')],
    ),
  ];

  @override
  Future<List<FreeTime>> freeTimes(String workspaceId, {required String serviceId, String? practitionerId,
      required DateTime day}) async =>
      [FreeTime(practitionerId: 'p-lea', startsAt: _start, endsAt: _start.add(const Duration(hours: 1)))];

  @override
  Future<AppointmentAnswer> book(String workspaceId, {required String requestId, required String serviceId,
      String? practitionerId, required DateTime startsAt, required String memberId}) async {
    asked.add((practitionerId: practitionerId, startsAt: startsAt));
    if (startsAt == _start) {
      throw PostgrestException(
        message: 'refused',
        code: DkCode.dko08,
        details: '{"reason": "taken", "next": [{"practitioner_id": "p-lea", "starts_at": "${_later.toIso8601String()}", '
            '"ends_at": "${_later.add(const Duration(hours: 1)).toIso8601String()}"}]}',
      );
    }
    return AppointmentAnswer(
      booking: const SessionBookingAnswer(bookingId: 'b-1', state: SessionBookingState.booked),
      sessionId: 's-1',
      practitionerId: 'p-lea',
      startsAt: startsAt,
      endsAt: startsAt.add(const Duration(hours: 1)),
    );
  }

  /// #3637 -- moving to the first free time is refused as too late; any other time moves it.
  @override
  Future<AppointmentAnswer> reschedule(String workspaceId, {required String requestId, required String bookingId,
      String? practitionerId, required DateTime startsAt}) async {
    moved.add((bookingId: bookingId, startsAt: startsAt));
    if (moved.length == 1) {
      throw const PostgrestException(message: 'refused', code: DkCode.dko08, details: '{"reason": "too_late"}');
    }
    return AppointmentAnswer(
      booking: const SessionBookingAnswer(bookingId: 'b-2', state: SessionBookingState.booked),
      sessionId: 's-2',
      practitionerId: 'p-lea',
      startsAt: startsAt,
      endsAt: startsAt.add(const Duration(hours: 1)),
    );
  }
}

Future<void> _pump(WidgetTester tester, _Port port, {Set<WorkspaceFeature>? features}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
        appointmentPortProvider.overrideWithValue(port),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/book'));
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

Finder _keyStarting(String prefix) =>
    find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix));

void main() {
  testWidgets('a time taken meanwhile offers the next free times; picking one books it', (tester) async {
    final port = _Port();
    await _pump(tester, port);
    await tester.tap(_key('appointment-open'));
    await tester.pumpAndSettle();
    expect(_key('appointment-practitioner-p-lea'), findsOneWidget);
    await tester.tap(_key('appointment-day-1'));
    await tester.pumpAndSettle();
    await tester.tap(_keyStarting('appointment-time-').first);
    await tester.pumpAndSettle();
    await tester.tap(_key('appointment-confirm'));
    await tester.pumpAndSettle();
    expect(port.asked.single.practitionerId, isNull, reason: 'anyone, as picked by default');
    final next = _keyStarting('appointment-next-');
    expect(next, findsOneWidget);
    await tester.ensureVisible(next);
    await tester.tap(next);
    await tester.pumpAndSettle();
    await tester.ensureVisible(_key('appointment-confirm'));
    await tester.tap(_key('appointment-confirm'));
    await tester.pumpAndSettle();
    expect(port.asked.last.startsAt, _later);
    expect(_key('appointment-confirm'), findsNothing, reason: 'booked: back on Classes');
  });

  testWidgets('#3637 moving an appointment offers its service only, says a refusal, then moves it', (tester) async {
    final port = _Port();
    await _pump(tester, port);
    unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/sessions/appointment?move=b-1&service=svc-massage'));
    await tester.pumpAndSettle();
    expect(_key('appointment-service-svc-massage'), findsOneWidget);
    await tester.tap(_key('appointment-day-1'));
    await tester.pumpAndSettle();
    await tester.tap(_keyStarting('appointment-time-').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(_key('appointment-confirm'));
    await tester.tap(_key('appointment-confirm'));
    await tester.pumpAndSettle();
    expect(port.moved.single.bookingId, 'b-1', reason: 'the booking named is the one moved');
    expect(port.asked, isEmpty, reason: 'moving books nothing new');
    expect(find.textContaining('can no longer be moved'), findsOneWidget, reason: 'the refusal in words');
    await tester.tap(_keyStarting('appointment-time-').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(_key('appointment-confirm'));
    await tester.tap(_key('appointment-confirm'));
    await tester.pumpAndSettle();
    expect(port.moved, hasLength(2), reason: 'picked again after the refusal, the move is sent again');
    expect(_key('appointment-confirm'), findsNothing, reason: 'moved: back where it was opened from');
  });

  testWidgets('without the appointments Classes shows no way to one', (tester) async {
    await _pump(tester, _Port(), features: WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.sessionAppointments));
    expect(_key('appointment-open'), findsNothing);
  });
}
