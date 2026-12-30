// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Booting with an upcoming reservation schedules its check-in reminder. A business on a chosen date has none: the device rings by
// the real clock. Back in real time they return.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/demo_workspace_clock.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/fake_notification_service.dart';
import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';

void main() {
  testWidgets('booting with an upcoming reservation schedules its reminder',
      (tester) async {
    final notifications = FakeNotificationService();
    final start = kTestNow.add(const Duration(hours: 3));
    final reservations = FakeReservationRepository()
      ..reservations.add(
        Reservation(
          id: 'res-up',
          workspaceId: 'ws-1',
          seatId: 'seat-4',
          memberId: 'member-1',
          startsAt: start,
          endsAt: start.add(const Duration(hours: 4)),
          status: ReservationStatus.reserved,
        ),
      );
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(
          notifications: notifications,
          reservations: reservations,
          floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        ),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(notifications.rescheduleCalls, isNotEmpty);
    expect(notifications.lastReminders, hasLength(1));
    expect(notifications.lastReminders.single.reservationId, 'res-up');
    expect(notifications.lastReminders.single.body, contains('A1'));
  });

  testWidgets('a chosen date takes the reminders away, and real time brings them again', (tester) async {
    final notifications = FakeNotificationService();
    final start = kTestNow.add(const Duration(hours: 3));
    final clocks = DemoWorkspaceClockRepository(now: () => kTestNow);
    final workspaces = FakeWorkspaceRepository.withWorkspace();
    workspaces.workspaces[0] = workspaces.workspaces[0].copyWith(environment: 'dev');
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(
          notifications: notifications,
          workspace: workspaces,
          workspaceClocks: clocks,
          reservations: FakeReservationRepository()
            ..reservations.add(
              Reservation(
                id: 'res-up',
                workspaceId: 'ws-1',
                seatId: 'seat-4',
                memberId: 'member-1',
                startsAt: start,
                endsAt: start.add(const Duration(hours: 4)),
                status: ReservationStatus.reserved,
              ),
            ),
          floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        ),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(notifications.lastReminders, hasLength(1), reason: 'a test business in real time rings as a real one');

    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    await clocks.choose('ws-1', kTestNow.subtract(const Duration(days: 1)), revision: 0);
    container.invalidate(workspaceClockProvider('ws-1'));
    await tester.pumpAndSettle();
    expect(notifications.lastReminders, isEmpty);

    await clocks.reset('ws-1', revision: 1);
    container.invalidate(workspaceClockProvider('ws-1'));
    await tester.pumpAndSettle();
    expect(notifications.lastReminders, hasLength(1));
  });
}
