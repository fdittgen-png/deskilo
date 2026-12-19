// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month calendar: today preselected, mine and others' markers, the
// Everyone view, series cancellation and pull-to-refresh.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';

Reservation todayReservation({
  String id = 'res-1',
  String memberId = 'member-1',
  String? seriesId,
  int startHour = 9,
}) {
  final start =
      WorkspaceTime.at(kTestNow.year, kTestNow.month, kTestNow.day, startHour);
  return Reservation(
    id: id,
    workspaceId: 'ws-1',
    seatId: 'seat-4',
    memberId: memberId,
    startsAt: start,
    endsAt: start.add(const Duration(hours: 2)),
    status: ReservationStatus.reserved,
    seriesId: seriesId,
  );
}

Future<FakeReservationRepository> pumpCalendar(
  WidgetTester tester, {
  List<Reservation> seed = const [],
  Member? member,
  FakeReservationRepository? repo,
}) async {
  final plans = FakeFloorPlanRepository()..seedSmallPlan();
  final reservations = (repo ?? FakeReservationRepository())
    ..reservations.addAll(seed);
  final workspace = FakeWorkspaceRepository.withWorkspace(
      // #718 — these test the CLASSIC calendar; the hub has its own file.
      featureFlags: const {'calendarHub': false},
    )
    ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'};
  if (member != null) workspace.myMember = member;
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        floorPlan: plans,
        reservations: reservations,
        workspace: workspace,
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Calendar'));
  await tester.pumpAndSettle();
  return reservations;
}

void main() {
  // #490 — the fixture workspace is Europe/Berlin; anchor the SEEDS to
  // it too, so the suite passes on any device timezone.
  setUpAll(() => WorkspaceTime.install('Europe/Berlin'));
  tearDownAll(WorkspaceTime.reset);
  testWidgets(
      'landscape splits the month + controls into a side panel (no overflow)',
      (tester) async {
    // Phone-landscape: the split engages and the day list fills the rest.
    // A RenderFlex overflow would fail this test.
    tester.view.physicalSize = const Size(760, 360);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await pumpCalendar(tester, seed: [todayReservation()]);

    // #1183 — by key: the zoom cluster lies down on a short
    // canvas and brings VerticalDividers of its own.
    expect(find.byKey(const ValueKey('split-divider')), findsOneWidget);
    // The month grid and the day's reservation both render.
    expect(find.text('May 2026'), findsOneWidget);
    expect(find.textContaining('A1'), findsOneWidget);
  });

  testWidgets('today is preselected and lists my reservation with seat name',
      (tester) async {
    await pumpCalendar(tester, seed: [todayReservation()]);

    expect(find.textContaining('09:00'), findsOneWidget);
    expect(find.textContaining('A1'), findsOneWidget);
  });

  testWidgets(
      'month markers: red = mine, blue = others, BOTH dots when a day '
      'carries both (field request)', (tester) async {
    // Admin so the Everyone switch is available.
    await pumpCalendar(
      tester,
      seed: [
        todayReservation(),
        todayReservation(id: 'res-x', memberId: 'member-2', startHour: 14),
      ],
    );

    Iterable<Color?> dotColors() => tester
        .widgetList<Icon>(find.byIcon(Icons.circle))
        .where((i) => i.size == 5)
        .map((i) => i.color);

    // Mine tab: only my booking today → a red marker, no blue.
    expect(dotColors(), contains(const Color(0xFFEF5350)));
    expect(dotColors(), isNot(contains(const Color(0xFF42A5F5))));

    // Everyone: today carries my booking AND Ana's — BOTH dots show.
    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();
    expect(dotColors(), contains(const Color(0xFFEF5350)));
    expect(dotColors(), contains(const Color(0xFF42A5F5)));
  });

  testWidgets("Everyone shows the whole community's reservations",
      (tester) async {
    await pumpCalendar(
      tester,
      seed: [todayReservation(id: 'res-x', memberId: 'member-2')],
    );

    expect(find.text('No reservations on this day.'), findsOneWidget);

    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();

    // The card's location line carries both the seat and the occupant in
    // Everyone mode ("A1 · Ana").
    expect(find.textContaining('A1'), findsOneWidget);
    expect(find.textContaining('Ana'), findsOneWidget);
  });

  testWidgets('a plain member gets the Everyone toggle too — the plan and '
      'the week grid already show everybody', (tester) async {
    await pumpCalendar(
      tester,
      member: const Member(
        id: 'member-1',
        workspaceId: 'ws-1',
        userId: 'user-1',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
      ),
      seed: [todayReservation(id: 'res-x', memberId: 'member-2')],
    );

    expect(find.text('Everyone'), findsOneWidget);
    expect(find.text('No reservations on this day.'), findsOneWidget);

    await tester.tap(find.text('Everyone'));
    await tester.pumpAndSettle();

    expect(find.textContaining('A1'), findsOneWidget);
    expect(find.textContaining('Ana'), findsOneWidget);
  });

  testWidgets('cancel this-and-following stops the series from that instance',
      (tester) async {
    final now = kTestNow;
    final seed = [
      todayReservation(id: 'res-a', seriesId: 'series-1'),
      todayReservation(id: 'res-b', seriesId: 'series-1')
          .copyWith(
        startsAt: WorkspaceTime.at(now.year, now.month, now.day, 9)
            .add(const Duration(days: 7)),
        endsAt: WorkspaceTime.at(now.year, now.month, now.day, 11)
            .add(const Duration(days: 7)),
      ),
    ];
    final repo = await pumpCalendar(tester, seed: seed);

    await tester.tap(find.byKey(const ValueKey('calendar-reservation-actions')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel this and following'));
    await tester.pumpAndSettle();

    expect(
      repo.reservations
          .where((r) => r.status == ReservationStatus.cancelled)
          .length,
      2,
    );
  });

  testWidgets('pull-to-refresh surfaces bookings made elsewhere (#111)',
      (tester) async {
    final repo = await pumpCalendar(tester);
    expect(find.text('No reservations on this day.'), findsOneWidget);

    // A booking lands after the calendar cached its month (e.g. on the
    // Plan tab of another device) — the user pulls to refresh.
    repo.reservations.add(todayReservation());
    // The EmptyState (#209) centers the text; its center can sit outside
    // the viewport — fling the day list's scrollable itself instead.
    await tester.fling(
      find
          .descendant(
            of: find.byType(RefreshIndicator),
            matching: find.byType(Scrollable),
          )
          .first,
      const Offset(0, 300),
      1000,
    );
    await tester.pumpAndSettle();

    expect(find.text('No reservations on this day.'), findsNothing);
    expect(find.textContaining('09:00'), findsOneWidget);
  });

  testWidgets(
      '#611 — month navigation still lands on the right month after the '
      'slide settles (next, then twice back)', (tester) async {
    await pumpCalendar(tester);
    expect(find.text('May 2026'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pumpAndSettle();
    expect(find.text('June 2026'), findsOneWidget);
    expect(find.text('May 2026'), findsNothing);

    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    expect(find.text('April 2026'), findsOneWidget);
    // April's grid: 30 days, no 31st — the OLD month's grid is gone.
    expect(find.text('31'), findsNothing);
  });

  testWidgets(
      'a failed month read is unavailable, not an empty day (#1848)',
      (tester) async {
    final repo = FakeReservationRepository()..failWindowReads = true;
    await pumpCalendar(tester, repo: repo);
    const banner = ValueKey('reserve-availability-unavailable');
    expect(find.byKey(banner), findsOneWidget);
    expect(find.text('No reservations on this day.'), findsNothing);
    repo.failWindowReads = false;
    await tester.tap(find.descendant(
        of: find.byKey(banner),
        matching: find.byKey(const ValueKey('inline-banner-action'))));
    await tester.pumpAndSettle();
    expect(find.byKey(banner), findsNothing);
    expect(find.text('No reservations on this day.'), findsOneWidget);
  });
}
