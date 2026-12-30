// SPDX-License-Identifier: AGPL-3.0-or-later
// The booking decision names its resource, person and exact window before
// ratings; mode changes are visible, and confirmation stays reachable.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet_parts.dart';
import 'package:deskilo/features/reservations/presentation/widgets/place_feedback_bar.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/overage_policy.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_credit_repository.dart';
import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/screens/reserve_hub.dart';

/// Counts how often bookings are asked for.
class _CountedReads extends FakeReservationRepository {
  int reads = 0;

  @override
  Future<List<Reservation>> fetchWindow(String workspaceId, {required DateTime from, required DateTime to}) {
    reads++;
    return super.fetchWindow(workspaceId, from: from, to: to);
  }
}

/// Taps the free seat of the plan, which opens the booking sheet for it.
Future<void> _openSheet(WidgetTester tester) async {
  await tester.tapAt(seatCenter(tester));
  await tester.pumpAndSettle();
}

void main() {
  // #3066 — the invariant: the Reserve button stays inside the screen, with
  // the rating collapsed, on a desktop window and on a phone.
  for (final size in const [Size(1192, 760), Size(390, 844)]) {
    testWidgets('the confirm button is visible at ${size.width.toInt()}x'
        '${size.height.toInt()}', (tester) async {
      await pumpHub(tester, size: size);
      await _openSheet(tester);
      final confirm = find.byKey(const ValueKey('booking-confirm'));
      expect(confirm, findsOneWidget);
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(size.height));
      expect(find.byType(PlaceFeedbackBar), findsNothing,
          reason: 'the rating is one tap away, not above the button');
      expect(tester.takeException(), isNull);
    });
  }

  /// A month whose plan holds [included] half-days, [used] of them used, and what one beyond costs.
  DemoMoney month({int included = 4, int used = 4, OveragePolicy policy = OveragePolicy.blocked}) {
    final money = DemoMoney();
    return money
      ..statement = money.statement.copyWith(
        includedHalfDays: included,
        usedHalfDays: used,
        extraHalfDays: 0,
        overageCents: 0,
        overagePolicy: policy,
        overageRateCents: 1500,
      );
  }

  /// The hub with Ines, whose plan is used up, and the ten half-days her carnet has; the sheet is open for her.
  Future<void> openForInes(
    WidgetTester tester, {
    int carnet = 10,
    OveragePolicy policy = OveragePolicy.blocked,
    Size size = const Size(390, 1600),
    bool oneCatalogue = false,
    bool halfDays = false,
  }) async {
    await pumpHub(
      tester,
      size: size,
      money: month(policy: policy),
      credits: FakeCreditRepository()..balances['member-2'] = carnet,
      configureWorkspace: (w) {
        final space = w.workspaces[0];
        if (halfDays) w.bookingGranularities[space.id] = BookingGranularity.halfDay;
        w.workspaces[0] = space.copyWith(vatRegime: 'vat_registered', wholeDayCountsTwoFrom: DateTime(2000), featureFlags: {...space.featureFlags, 'bookForOthers': true, 'useCatalogue': oneCatalogue});
        w.memberNames = {'member-1': 'Flo', 'member-2': 'Ines'};
        w.otherMembers
          ..clear()
          ..add(Member(
            id: 'member-2',
            workspaceId: 'ws-1',
            isAdmin: false,
            isOwner: false,
            userId: 'user-2',
            status: MemberStatus.active,
            subscriptionPct: 0,
            overagePolicy: policy,
          ));
      },
    );
    await _openSheet(tester);
    final member = find.byKey(const ValueKey('booking-for-member'));
    await tester.ensureVisible(member);
    await tester.tap(member);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ines').last);
    await tester.pumpAndSettle();
  }

  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('booking for Ines says what it uses of her carnet at ${width.toInt()} px', (tester) async {
      await openForInes(tester, size: Size(width, 1600));
      expect(find.text('Ines — Uses 1 of 10 carnet half-days'), findsOneWidget);
      expect(find.byKey(const ValueKey('booking-charge-context')), findsNothing, reason: 'the line gives the answer');
      expect(find.textContaining('your'), findsNothing, reason: 'the desk is not the one booked');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a full day reads two half-days, a morning one', (tester) async {
    await openForInes(tester, halfDays: true);
    await tester.tap(find.text('Full day').last);
    await tester.pumpAndSettle();
    expect(find.text('Ines — Uses 2 of 10 carnet half-days'), findsOneWidget);
    await tester.tap(find.text('Morning').last);
    await tester.pumpAndSettle();
    expect(find.text('Ines — Uses 1 of 10 carnet half-days'), findsOneWidget);
  });

  testWidgets('without a carnet the desk reads the refusal before the tap, and what to do next', (tester) async {
    await openForInes(tester, carnet: 0);
    expect(
      find.text('Ines — Monthly half-day quota reached. More half-days come from a carnet or a larger plan, on the member’s page.'),
      findsOneWidget,
    );
  });

  testWidgets('pay-as-you-go reads what the half-day costs, and leaves the carnet alone', (tester) async {
    await openForInes(tester, policy: OveragePolicy.payg);
    expect(find.text('Ines — Outside the plan: €15.00 incl. VAT'), findsOneWidget);
    expect(find.textContaining('carnet'), findsNothing);
  });

  testWidgets('where other passes may cover a half-day nothing is claimed of a carnet or a refusal', (tester) async {
    await openForInes(tester, carnet: 0, oneCatalogue: true);
    expect(find.text('Ines — 1 half-day beyond the plan'), findsOneWidget);
    expect(find.byKey(const ValueKey('booking-charge-context')), findsOneWidget);
  });

  testWidgets('the sheet asks for no booking: those of its day are on the plan already', (tester) async {
    final repo = _CountedReads();
    await pumpHub(tester, repo: repo, money: month(included: 46, used: 12));
    final read = repo.reads;
    await _openSheet(tester);
    expect(find.text('Within the plan: 13 of 46 half-days used'), findsOneWidget);
    expect(repo.reads, read);
  });

  testWidgets('From moved to 18:00 keeps the hour that was chosen', (tester) async {
    await pumpHub(tester, size: const Size(390, 1600), granularity: BookingGranularity.flexible);
    await _openSheet(tester);
    BookingTimeTile tile(String which) => tester.widget(find.byKey(ValueKey('booking-$which-tile')));
    Future<void> pick(String which, int hour) async {
      tile(which).onPicked(TimeOfDay(hour: hour, minute: 0));
      await tester.pumpAndSettle();
    }

    await pick('from', 12);
    await pick('until', 13);
    await pick('from', 18);
    expect((tile('from').value.hour, tile('until').value.hour, tile('until').value.minute), (18, 19, 0));
  });

  testWidgets(
    'real seat entry names its context before feedback and keeps confirm visible',
    (tester) async {
      await pumpHub(tester, size: const Size(360, 640), money: month(included: 46, used: 12));
      await _openSheet(tester);
      final resource = find.byKey(const ValueKey('booking-review-resource'));
      final text = tester.widget<Text>(resource).data!;
      expect(text, contains('Ground floor'));
      expect(text, contains('Window desk'));
      expect(text, contains('A1'));
      expect(find.text('Within the plan: 13 of 46 half-days used'), findsOneWidget);
      expect(find.byKey(const ValueKey('booking-charge-context')), findsNothing);
      // #3066 — the rating is collapsed below the context, one tap away.
      final rate = find.byKey(const ValueKey('booking-rate-place'));
      expect(
        tester.getTopLeft(resource).dy,
        lessThan(tester.getTopLeft(rate).dy),
      );
      expect(find.byType(PlaceFeedbackBar), findsNothing);
      await tester.ensureVisible(rate);
      await tester.tap(rate);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(PlaceFeedbackBar), findsOneWidget);
      final confirm = find.byKey(const ValueKey('booking-confirm'));
      expect(tester.getRect(confirm).bottom, lessThanOrEqualTo(640));
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(find.byType(BookingSheet), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'future/now switching reviews the actual window and the chosen person',
    (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final now = DateTime(2026, 5, 13, 10);
      final future = DateTime(2026, 5, 14, 8);
      BookingChoice? choice;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: FilledButton(
                child: const Text('open'),
                onPressed: () async {
                  choice = await showModalBottomSheet<BookingChoice>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => BookingSheet(
                      seatName: 'Room 1',
                      resourceContext: const ['Demo', 'Ground floor'],
                      timezone: 'Europe/Berlin',
                      start: future,
                      initialEnd: DateTime(2026, 5, 14, 12),
                      cap: null,
                      capped: false,
                      walkUp: false,
                      now: now,
                      fixedEnd: true,
                      granularity: BookingGranularity.halfDay,
                      walkUpOption: (
                        start: now,
                        end: DateTime(2026, 5, 13, 12),
                        cap: null,
                        capped: false,
                      ),
                      myMemberId: 'flo',
                      members: const [
                        (id: 'flo', name: 'Flo'),
                        (id: 'ana', name: 'Ana'),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      String summary() => tester
          .widget<Text>(find.byKey(const ValueKey('booking-window-summary')))
          .data!;
      expect(summary(), contains('Tomorrow'));
      await tester.tap(find.byKey(const ValueKey('booking-mode-check-in')));
      await tester.pumpAndSettle();
      expect(summary(), contains('Today'));
      await tester.tap(find.byKey(const ValueKey('booking-mode-reserve')));
      await tester.pumpAndSettle();
      expect(summary(), contains('Tomorrow'));
      final member = find.byKey(const ValueKey('booking-for-member'));
      await tester.ensureVisible(member);
      await tester.tap(member);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ana').last);
      await tester.pumpAndSettle();
      expect(find.text('Booking for: Ana'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('booking-confirm')));
      await tester.pumpAndSettle();
      expect(choice?.forMemberId, 'ana');
      expect(choice?.start, future);
      expect(choice?.walkUp, isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
