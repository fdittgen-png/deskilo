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
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

final _start = kTestNow.add(const Duration(days: 1)).toUtc();
final _later = _start.add(const Duration(hours: 2));

class _Port implements AppointmentPort {
  final List<({String? practitionerId, DateTime startsAt})> asked = [];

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

  @override
  Future<AppointmentAnswer> reschedule(String workspaceId, {required String requestId, required String bookingId,
      String? practitionerId, required DateTime startsAt}) => throw UnimplementedError('this page books, it moves nothing');
}

/// The app at 390 x 844 on the page [at]; null stays where the business opens.
Future<void> _pump(WidgetTester tester, _Port port, {
  Set<WorkspaceFeature>? features,
  List<Override> more = const [],
  String? at = '/sessions/book',
}) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue(features ?? WorkspaceFeature.values.toSet()),
        appointmentPortProvider.overrideWithValue(port),
        ...more,
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (at == null) return;
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(at));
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

  testWidgets('a practice without classes: from the business to a free time in at most three taps', (tester) async {
    await _pump(tester, _Port(), at: null, more: [
      upcomingSessionsProvider.overrideWith((ref, _) async => const []),
      // a client: they book, and read nothing of the practice
      myPermissionsProvider.overrideWithValue({WorkspacePermission.makeReservations}),
    ]);
    var taps = 0;
    Future<void> tap(Finder what) async {
      taps++;
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    final entry = find.text('Classes');
    if (entry.evaluate().isEmpty) await tap(find.byIcon(Icons.menu).first);
    await tap(entry.last);
    expect(find.textContaining('No class is planned'), findsNothing);
    expect(find.text('Choose a service and the time that suits you.'), findsOneWidget);
    await tap(find.widgetWithText(FilledButton, 'Book an appointment'));
    expect(_keyStarting('appointment-time-'), findsWidgets);
    expect(taps, lessThanOrEqualTo(3));
  });

  for (final scale in [1.0, 2.0]) {
    testWidgets('the button that books keeps room above and below its lines, text at ${(scale * 100).round()} %', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _pump(tester, _Port());
      await tester.tap(_key('appointment-open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(_key('appointment-day-1'));
      await tester.tap(_key('appointment-day-1'));
      await tester.pumpAndSettle();
      final time = _keyStarting('appointment-time-').first;
      await tester.ensureVisible(time);
      await tester.tap(time);
      await tester.pumpAndSettle();
      await tester.ensureVisible(_key('appointment-confirm'));
      await tester.pumpAndSettle();
      final button = tester.getRect(find.descendant(of: _key('appointment-confirm'), matching: find.byType(Material)));
      final words = tester.getRect(find.descendant(of: _key('appointment-confirm'), matching: find.byType(Text)));
      expect(words.height, greaterThan(30 * scale), reason: 'two lines or more');
      expect(words.top - button.top, greaterThanOrEqualTo(6));
      expect(button.bottom - words.bottom, greaterThanOrEqualTo(6));
    });
  }

  testWidgets('without the appointments Classes shows no way to one', (tester) async {
    await _pump(tester, _Port(), features: WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.sessionAppointments));
    expect(_key('appointment-open'), findsNothing);
  });
}
