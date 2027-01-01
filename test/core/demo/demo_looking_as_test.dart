// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever a visitor looks through, they look at the same records. A member opens the coworking Demo, the visitor turns to
// the owner, who reads that member's statement, and back: every id, balance and next number is the one of the first moment.
// One booking the member then makes on purpose is the only difference, in both views; and starting over brings back the
// figures the Demo opened with.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/presentation/demo_environment.dart';
import 'package:deskilo/features/money/providers/money_queries_providers.dart';
import 'package:deskilo/features/plan/domain/half_day_windows.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_free_seat.dart';
import '../../helpers/demo_journey.dart';
import '../../helpers/demo_page_orders.dart';

/// A fixed number of frames: the Demo keeps timers and streams alive.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The container the pages of the Demo read now.
ProviderContainer _pages(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));

/// Goes to [location] and waits for its page.
Future<void> _go(WidgetTester tester, String location) async {
  _pages(tester).read(routerProvider).go(location);
  await _frames(tester);
}

/// Looks through [persona] with the bar above the pages, as a visitor does.
Future<void> _lookAs(WidgetTester tester, DemoPersona persona) async {
  await tester.tap(find.byKey(DemoControls.viewAsKey));
  await _frames(tester);
  await tester.tap(find.byKey(DemoControls.viewAsOption(persona)));
  await _frames(tester);
}

/// What the account of the member and their month say to whoever looks now.
Future<Object> _account(WidgetTester tester, DateTime today) async {
  final accounts = _pages(tester).read(memberAccountQueriesProvider);
  final account = await accounts.fetchMemberAccount(
    DemoPersona.member.memberId,
  );
  final month = await accounts.fetchStatement(
    DemoPersona.member.memberId,
    yearMonth(today.year, today.month),
  );
  return (
    account.creditCents,
    account.openTotalCents,
    account.netPositionCents,
    month.balanceCents,
    [for (final i in account.openInvoices) i.number].join(" "),
  );
}

void main() {
  for (final width in [390.0, 1280.0]) {
    testWidgets(
      'member, owner and back at ${width.toInt()} dp: the same records, until the member books',
      (tester) async {
        tester.view.physicalSize = Size(width, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final journey = DemoJourney.start(persona: DemoPersona.member);
        addTearDown(journey.dispose);
        journey.root
            .read(pendingDemoLinkProvider.notifier)
            .hold(
              const DemoLink(
                persona: DemoPersona.member,
                workspaceId: demoFirstSpaceId,
                to: '/reserve',
              ),
            );
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: journey.root,
            child: const DeskiloRoot(),
          ),
        );
        await demoOpened(tester);
        final today = journey.fixture.seededAt;
        Future<Map<String, Object>> records() =>
            demoRecordsOf(journey.fixture, DemoSpaceKey.home);
        final first = await records();
        final owes = await _account(tester, today);

        await _lookAs(tester, DemoPersona.owner);
        await _go(tester, '/members/${DemoPersona.member.memberId}');
        await _go(tester, '/invoices/customer/${DemoPersona.member.memberId}');
        expect(
          await _account(tester, today),
          owes,
          reason: 'the owner reads the balance the member reads',
        );
        expect(await records(), first, reason: 'after the owner read the statement');

        await _lookAs(tester, DemoPersona.member);
        await _go(tester, '/me');
        expect(await _account(tester, today), owes);
        expect(await records(), first, reason: 'back at the member');

        // the member books a free desk
        final fixture = journey.fixture;
        final free = freeSeatForPass(
          fixture.floorPlan.seats,
          fixture.reservations.reservations,
          today.add(const Duration(days: 7)),
          startMinutes: 8 * 60,
          endMinutes: 20 * 60,
        );
        final morning = HalfDayWindows.morning(free.day);
        final booked = await _pages(tester)
            .read(reservationRepositoryProvider)
            .create(
              workspaceId: demoFirstSpaceId,
              seatId: free.seatId,
              startsAt: morning.start,
              endsAt: morning.end,
            );
        Future<List<String>> seen() async => [
          for (final r
              in await _pages(tester)
                  .read(reservationRepositoryProvider)
                  .fetchWindow(
                    demoFirstSpaceId,
                    from: morning.start,
                    to: morning.end,
                  ))
            if (r.id == booked) '${r.memberId} ${r.seatId}',
        ];
        final hers = ['${DemoPersona.member.memberId} ${free.seatId}'];
        expect(await seen(), hers);
        final after = await records();
        expect(
          (after['bookings']! as List).length,
          (first['bookings']! as List).length + 1,
        );
        expect(
          {...after}..remove('bookings'),
          {...first}..remove('bookings'),
          reason: 'a booking of a desk moves nothing else',
        );

        await _lookAs(tester, DemoPersona.owner);
        expect(
          await seen(),
          hers,
          reason: 'the owner sees the booking of the member',
        );
        await _go(tester, '/workspace-overview');
        expect(await records(), after, reason: 'and looking at it adds nothing');

        // reset, and a Demo opened later: the figures of the first moment
        await tester.tap(find.byKey(DemoControls.resetKey));
        await _frames(tester);
        await tester.tap(find.byKey(DemoControls.resetConfirmKey));
        await _frames(tester);
        expect(journey.persona, DemoPersona.member, reason: 'whom the visit started as');
        expect(await records(), first, reason: 'after "Reset the demo"');
        expect(await _account(tester, today), owes);
        expect(await seen(), isEmpty);
        await tester.pumpWidget(const SizedBox.shrink());
        final later = DemoJourney.start();
        addTearDown(later.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            key: UniqueKey(),
            container: later.root,
            child: const DeskiloRoot(),
          ),
        );
        await demoOpened(tester);
        expect(
          await demoRecordsOf(later.fixture, DemoSpaceKey.home),
          first,
          reason: 'a new start',
        );
      },
    );
  }
}
