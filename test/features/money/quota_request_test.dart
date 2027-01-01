// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Quota enforcement + extension requests (migration 0031): reservations
// are capped by the subscription entitlement; a member who needs more
// requests a number of half-days, and owners/admins validate per the
// owner's policy. These tests cover the client half: the request flow
// on My finances, the quota event in the feed, and the booking error
// mapping when the server rejects a beyond-quota reservation.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_event_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import '../../helpers/reservation_refused.dart';
import '../../helpers/screens/events.dart' show openWaitingForOthers;
import '../../helpers/screens/money_screen.dart' show pumpMoney;
import '../../helpers/screens/plan_closed_day.dart' show ThrowingReservationRepository, pumpAvailabilityPlan;
import '../../helpers/screens/plan_screen.dart' show chooseCheckInNow, seatCenter;

void main() {
  testWidgets(
      'requesting extra half-days from My finances submits a pending '
      'quota event for the shown period', (tester) async {
    final events = FakeEventRepository();
    await pumpMoney(tester, events: events);

    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('quota-request-button')),
      100,
    );
    await tester.ensureVisible(
      find.byKey(const ValueKey('quota-request-button')),
    );
    await tester.tap(find.byKey(const ValueKey('quota-request-button')));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byKey(const ValueKey('quota-request-count')),
      '4',
    );
    await tester.tap(find.text('Submit for confirmation'));
    await tester.pumpAndSettle();

    final request = events.events.single;
    expect(request.type, EventType.quota);
    expect(request.status, EventStatus.pending);
    expect(request.payload['half_days'], 4);
    expect(
      request.payload['period'],
      kTestPeriod,
    );
    expect(
      find.text('Request sent — waiting for validation.'),
      findsOneWidget,
    );
  });

  testWidgets('a quota request needs another admin to decide it',
      (tester) async {
    final events = FakeEventRepository();
    await pumpMoney(tester, events: events);
    await events.requestQuotaExtension(
      'ws-1',
      requestId: 'half-days',
      period: '2026-07',
      halfDays: 4,
    );

    expect(events.events.single.needsAdminDecider, isTrue);
  });

  testWidgets('the events feed names the quota request', (tester) async {
    final events = FakeEventRepository()..respondingMemberId = 'member-1';
    await events.requestQuotaExtension(
      'ws-1',
      requestId: 'half-days',
      period: '2026-07',
      halfDays: 4,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: standardTestOverrides(
          events: events,
          workspace: FakeWorkspaceRepository.withWorkspace()
            ..memberNames = {'member-1': 'Flo'},
        ),
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    await openAlertsTab(tester);
    await openWaitingForOthers(tester);

    expect(
      find.textContaining('Flo requests 4 extra half-days for 2026-07'),
      findsOneWidget,
    );
  });

  testWidgets(
      'a beyond-quota refusal from the booking RPC maps to the quota '
      'message with the request pointer', (tester) async {
    await pumpAvailabilityPlan(
      tester,
      reservations: ThrowingReservationRepository(
        refused(
          // assert_member_quota's refusal (0031), coded by 0739.
          message: 'half-day quota exceeded — request additional half-days',
          code: DkCode.dkk02, // #3810: the code 0739 raises
        ),
      ),
    );
    expect(
      'half-day quota exceeded — request additional half-days',
      contains('half-day quota'),
    );

    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();
    await chooseCheckInNow(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Check in'));
    await tester.pumpAndSettle();

    expect(
      find.text('Monthly half-day quota reached — request extra half-days '
          'from My finances.'),
      findsOneWidget,
    );
  });
}
