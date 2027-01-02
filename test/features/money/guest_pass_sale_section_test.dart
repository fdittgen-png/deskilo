// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5237 -- the pass part of a guest pass sale, as the desk (issueInvoices)
// sees it on a phone and at the desk: the days a pass may cover come from the
// space's today and its booking horizon, never from the draft, so picking a
// date again cannot widen them; every day of a multi-day pass is held to
// them; an offer or a place a refresh took away stays shown as unavailable;
// each control says what it does; and the summary says the days, the daily
// window, the clock, the charge and whether a payment is recorded.
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/guest_pass.dart';
import 'package:deskilo/features/money/presentation/widgets/guest_pass_sale_section.dart';
import 'package:deskilo/features/money/providers/guest_pass_taken_seam.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';
import 'package:deskilo/features/workspace/providers/workspace_rules_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _day = GuestPassOffer(id: 'day', name: 'Day pass', unit: GuestPassUnit.day, priceCents: 2400);
const _places = <GuestPassPlace>[(seatId: 'seat-1', label: 'Ground · A1')];

GuestPassDraft _draft(DateTime day, {int days = 1, GuestPassOffer? offer = _day, String? seatId = 'seat-1'}) =>
    GuestPassDraft(offer: offer, seatId: seatId, day: day, startMinutes: 540, endMinutes: 1080, days: days);

/// The section in a host that keeps its draft, as the screen does; answers
/// the draft as it stands.
Future<GuestPassDraft Function()> _pump(
  WidgetTester tester, {
  required GuestPassDraft draft,
  DateTime? now,
  int horizon = 10,
  List<GuestPassOffer> offers = const [_day],
  List<GuestPassPlace> places = _places,
  double width = 390,
  Set<String> Function(GuestPassTime time)? taken,
}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  var current = draft;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(now ?? DateTime(2026, 12, 18, 10))), realClockProvider.overrideWithValue(FixedClock(now ?? DateTime(2026, 12, 18, 10))),
        bookingPoliciesProvider.overrideWith((ref) async => BookingPolicies(advanceHorizonDays: horizon)),
        guestPassTakenSeatsProvider.overrideWith((ref, time) async => taken?.call(time) ?? const {}),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => GuestPassSaleSection(
                draft: current,
                offers: offers,
                places: places,
                currency: MoneyFormat('EUR', locale: 'en'),
                onChanged: (d) => setState(() => current = d),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return () => current;
}

/// Presses [target] and waits for what it does.
Future<void> _press(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

String _problem(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('guest-pass-problem'))).data ?? '';

DatePickerDialog _picker(WidgetTester tester) => tester.widget<DatePickerDialog>(find.byType(DatePickerDialog));

void main() {
  const two = <GuestPassPlace>[(seatId: 'seat-1', label: 'Ground · A1'), (seatId: 'seat-2', label: 'Ground · A2')];

  testWidgets('a taken place is marked and cannot be chosen, a free one can', (tester) async {
    final draft = await _pump(
      tester,
      draft: _draft(DateTime(2026, 12, 18), seatId: null),
      places: two,
      taken: (_) => {'seat-1'},
    );
    await _press(tester, find.byKey(const ValueKey('guest-pass-seat')));
    await _press(tester, find.text('Ground · A1 (taken at this time)').last);
    expect(draft().seatId, isNull);
    await _press(tester, find.text('Ground · A2').last);
    expect(draft().seatId, 'seat-2');
    expect(find.byKey(const ValueKey('guest-pass-problem')), findsNothing);
  });

  testWidgets('a chosen place that is taken on a later day says so, and is free again with fewer days', (tester) async {
    await _pump(
      tester,
      draft: _draft(DateTime(2026, 12, 18)),
      places: two,
      taken: (time) => {if (time.days > 1) 'seat-1'},
    );
    expect(find.byKey(const ValueKey('guest-pass-problem')), findsNothing);
    await _press(tester, find.byKey(const ValueKey('guest-pass-days-more')));
    expect(_problem(tester), 'This place is taken at the time of the pass. Choose another place or another time.');
    expect(find.text('Ground · A1 (taken at this time)'), findsOneWidget);
    await _press(tester, find.byKey(const ValueKey('guest-pass-days-less')));
    expect(find.byKey(const ValueKey('guest-pass-problem')), findsNothing);
  });

  for (final width in [390.0, 1366.0]) {
    testWidgets('the picker keeps the space\'s window however often a date is picked (${width.toInt()} dp)', (
      tester,
    ) async {
      final draft = await _pump(tester, draft: _draft(DateTime(2026, 12, 18)), width: width);
      for (var round = 0; round < 3; round++) {
        await tester.tap(find.byKey(const ValueKey('guest-pass-day')));
        await tester.pumpAndSettle();
        final picker = _picker(tester);
        expect(picker.firstDate, DateTime(2026, 12, 18), reason: 'the space\'s today, round $round');
        expect(picker.lastDate, DateTime(2026, 12, 28), reason: 'today + the 10-day horizon, round $round');
        // the last day it offers, then reopened: the window does not move
        await tester.tap(find.text('28'));
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      expect(draft().day, DateTime(2026, 12, 28));
      expect(find.byKey(const ValueKey('guest-pass-problem')), findsNothing);
      expect(tester.takeException(), isNull, reason: 'nothing overflows');
    });
  }

  testWidgets('a multi-day pass ending past the horizon is said, and the picker leaves room for its days', (
    tester,
  ) async {
    await _pump(tester, draft: _draft(DateTime(2026, 12, 27), days: 3));
    expect(_problem(tester), 'Bookings are open until Dec 28, 2026: the pass must end by then.');
    await tester.tap(find.byKey(const ValueKey('guest-pass-day')));
    await tester.pumpAndSettle();
    expect(_picker(tester).lastDate, DateTime(2026, 12, 26), reason: 'a three-day pass starts by the 26th');
    expect(_picker(tester).initialDate, DateTime(2026, 12, 26), reason: 'it opens on the nearest day allowed');
  });

  testWidgets('a draft the clock left behind is kept and asks for a new first day', (tester) async {
    final draft = await _pump(
      tester,
      draft: _draft(DateTime(2026, 12, 18)),
      now: DateTime(2026, 12, 19, 0, 5),
    );
    expect(draft().day, DateTime(2026, 12, 18), reason: 'nothing is changed for the person');
    expect(_problem(tester), 'The pass starts before today. Choose another first day.');
  });

  testWidgets('an offer taken off sale and a place gone stay shown, said unavailable', (tester) async {
    const ended = GuestPassOffer(id: 'day', name: 'Day pass', unit: GuestPassUnit.day, priceCents: 2400, active: false);
    final draft = await _pump(
      tester,
      draft: _draft(DateTime(2026, 12, 18), seatId: 'seat-gone'),
      offers: const [ended, GuestPassOffer(id: 'week', name: 'Week pass', unit: GuestPassUnit.day, priceCents: 9000)],
    );
    expect(find.text('Day pass (unavailable)'), findsOneWidget);
    expect(find.text('Place (unavailable)'), findsOneWidget);
    expect(_problem(tester), 'This pass is no longer on sale. Choose another pass.');
    expect(draft().offer?.id, 'day', reason: 'never swapped silently');
    expect(draft().seatId, 'seat-gone');
  });

  testWidgets('each control says what it does; the summary says days, window, clock, charge and payment', (
    tester,
  ) async {
    final draft = await _pump(tester, draft: _draft(DateTime(2026, 12, 18)), width: 1366);
    expect(find.byTooltip('One day fewer'), findsOneWidget);
    expect(find.byTooltip('One day more'), findsOneWidget);
    expect(find.text('9:00 AM'), findsWidgets, reason: 'the time follows the format, not a fixed HH:mm');
    expect(find.textContaining('1 day: Dec 18, 2026, 9:00 AM–6:00 PM ('), findsOneWidget);
    expect(find.text('No payment is recorded: the invoice stays open.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('guest-pass-days-more')));
    await tester.pumpAndSettle();
    expect(draft().days, 2);
    expect(find.textContaining('2 days: Dec 18, 2026 to Dec 19, 2026, 9:00 AM–6:00 PM each day'), findsOneWidget);
    expect(find.textContaining('2 ×'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('guest-pass-paid')));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: find.byKey(const ValueKey('guest-pass-method')), matching: find.text('Payment method')),
      findsOneWidget,
      reason: 'the method is named as a method, not as the switch above it',
    );
    expect(find.text('The payment is recorded with the sale.'), findsOneWidget);
  });

  group('the window as days', () {
    test('a leap day is inside a window that reaches it, the day after is not', () {
      final window = guestPassWindow(DateTime(2028, 2, 28), 1);
      expect(window.last, DateTime(2028, 2, 29));
      expect(guestPassProblems(_draft(DateTime(2028, 2, 29)), window: window), isEmpty);
      expect(
        guestPassProblems(_draft(DateTime(2028, 2, 29), days: 2), window: window),
        [GuestPassProblem.beyondHorizon],
      );
    });

    test('a summer-time change inside the pass counts calendar days, not hours', () {
      // Europe's spring change is on 2027-03-28; a device in such a zone
      // meets a 23-hour day there.
      final window = guestPassWindow(DateTime(2027, 3, 26), 4);
      expect(guestPassProblems(_draft(DateTime(2027, 3, 27), days: 4), window: window), isEmpty);
      expect(
        guestPassProblems(_draft(DateTime(2027, 3, 27), days: 5), window: window),
        [GuestPassProblem.beyondHorizon],
      );
    });

    test('the space\'s today at midnight: the day before is refused, today is fine', () {
      final window = guestPassWindow(DateTime(2026, 12, 19), 90);
      expect(guestPassProblems(_draft(DateTime(2026, 12, 18, 23, 59)), window: window), [GuestPassProblem.beforeToday]);
      expect(guestPassProblems(_draft(DateTime(2026, 12, 19)), window: window), isEmpty);
    });
  });
}
