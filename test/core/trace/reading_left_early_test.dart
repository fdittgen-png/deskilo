// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person leaves a page while one of its readings still waits for an answer.
// The reading then goes on alone: it must neither fail nor reach the trace as
// an error, and whoever asked for it once gets its answer.
import 'dart:async';

import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/trace/trace_provider_observer.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_resource_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart' show letterBusiness;
import '../../helpers/screens/events.dart' show adminMember;

/// Answers every reading of the classes with none.
class _NoSessions implements SessionBookingPort {
  @override
  Future<List<BookableSession>> upcoming(
    String workspaceId, {
    required DateTime from,
    required DateTime to,
  }) async => const [];

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  /// Opens [reading], leaves it while [answer] is awaited, and lets the answer
  /// come; then asks once more without staying.
  void leftEarly(
    String name,
    ProviderListenable<Object?> reading,
    ProviderListenable<Future<Object?>> once,
    List<Override> Function(Future<void> answer) overrides,
  ) {
    test('$name survives a person who leaves while it waits', () async {
      final trace = TraceLogger();
      final previous = TraceLogger.instance;
      TraceLogger.instance = trace;
      addTearDown(() => TraceLogger.instance = previous);
      final answer = Completer<void>();
      final c = ProviderContainer(
        overrides: overrides(answer.future),
        observers: const [TraceProviderObserver()],
        retry: (_, _) => null,
      );
      addTearDown(c.dispose);

      final page = c.listen(reading, (_, _) {});
      await pumpEventQueue();
      page.close();
      await pumpEventQueue();
      answer.complete();
      await pumpEventQueue();
      expect(trace.entries.map((e) => '${e.source}: ${e.errorType}'), isEmpty);
    });

    test('$name answers whoever asks once', () async {
      final answer = Completer<void>();
      final c = ProviderContainer(
        overrides: overrides(answer.future),
        retry: (_, _) => null,
      );
      addTearDown(c.dispose);
      final asked = c.read(once);
      await pumpEventQueue();
      answer.complete();
      await expectLater(asked, completes);
    });
  }

  final bookings = levelPeriodReservationsProvider('2026-12', '2026-12', 'l1');
  leftEarly('the bookings of a level', bookings, bookings.future, (answer) => [
    periodReservationsProvider('2026-12', '2026-12').overrideWith((ref) async {
      await answer;
      return const <Reservation>[];
    }),
    bookingTargetLevelsProvider.overrideWith((ref) async => const {}),
  ]);

  final sessions = upcomingSessionsProvider('ws-1');
  leftEarly('the list of the classes', sessions, sessions.future, (answer) => [
    sessionWeeksAheadProvider('ws-1').overrideWith((ref) async {
      await answer;
      return 4;
    }),
    sessionBookingPortProvider.overrideWithValue(_NoSessions()),
  ]);

  final name = accountMemberNameProvider('user-1');
  leftEarly('the name of an account', name, name.future, (answer) => [
    workspaceMembersProvider.overrideWith((ref) async {
      await answer;
      return const <Member>[];
    }),
    memberNamesProvider.overrideWith((ref) async => const {}),
  ]);

  leftEarly(
    'the list of what waits for my decision',
    myPendingEventsProvider,
    myPendingEventsProvider.future,
    (answer) => [
      myMemberProvider.overrideWith((ref) async {
        await answer;
        return adminMember('member-1');
      }),
      validationPoliciesProvider.overrideWith((ref) async => const []),
      eventDecisionsProvider.overrideWith((ref) async => const {}),
      eventsProvider.overrideWith((ref) async => const <WorkspaceEvent>[]),
    ],
  );

  leftEarly(
    'the overview of the decisions',
    decisionOverviewProvider,
    decisionOverviewProvider.future,
    (answer) => [
      currentWorkspaceProvider.overrideWith((ref) async {
        await answer;
        return letterBusiness();
      }),
      eventsProvider.overrideWith((ref) async => const <WorkspaceEvent>[]),
      eventRepositoryProvider.overrideWithValue(FakeEventRepository()),
    ],
  );
}
