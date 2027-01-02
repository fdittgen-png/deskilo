// SPDX-License-Identifier: AGPL-3.0-or-later
// #3284 — the booking sheet says "present" one way, and the review shows the
// half-days left this month when the statement answered (the sentence on how
// the charge is settled stays either way).
import 'package:deskilo/features/reservations/domain/booking_use.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_review_summary.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/features/reservations/providers/booking_use_provider.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// The booking the review asks about.
final _ask = BookingUseAsk(
  memberId: 'flo',
  seatId: null,
  windows: [(start: DateTime(2026, 5, 14, 8), end: DateTime(2026, 5, 14, 12))],
);

final _now = DateTime(2026, 5, 13, 10);

Widget _sheet({required bool offerModes, List<({String id, String name})> members = const [(id: 'flo', name: 'Flo')]}) =>
    BookingSheet(
  seatName: 'A1',
  resourceContext: const ['Demo'],
  timezone: 'Europe/Berlin',
  start: DateTime(2026, 5, 13, 8),
  initialEnd: DateTime(2026, 5, 13, 12),
  cap: null,
  capped: false,
  walkUp: false,
  now: _now,
  fixedEnd: true,
  granularity: BookingGranularity.halfDay,
  walkUpOption: offerModes
      ? (start: _now, end: DateTime(2026, 5, 13, 12), cap: null, capped: false)
      : null,
  myMemberId: 'flo',
  members: members,
);

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  List<Override> overrides = const [],
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      retry: (_, _) => null,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  const checkIn = ValueKey('booking-check-in-now');
  testWidgets(
    'a live window with the mode selector has no second check-in switch',
    (tester) async {
      await _pump(
        tester,
        _sheet(offerModes: true),
        overrides: [
          bookingUseProvider.overrideWith((_, _) => null),
        ],
      );
      expect(
        find.byKey(const ValueKey('booking-sheet-booking-mode-selector')),
        findsOneWidget,
      );
      expect(find.byKey(checkIn), findsNothing);
    },
  );

  testWidgets('without a selector the switch is the one way to check in', (
    tester,
  ) async {
    await _pump(
      tester,
      _sheet(offerModes: false),
      overrides: [
        bookingUseProvider.overrideWith((_, _) => null),
      ],
    );
    expect(find.byKey(checkIn), findsOneWidget);
  });

  testWidgets('a booking for somebody else offers no check-in: they are not at the desk', (tester) async {
    await _pump(
      tester,
      _sheet(offerModes: false, members: const [(id: 'ana', name: 'Ana')]),
      overrides: [
        bookingUseProvider.overrideWith((_, _) => null),
      ],
    );
    expect(find.byKey(checkIn), findsNothing);
  });

  Widget summary() => BookingReviewSummary(
    resource: const ['A1'],
    person: 'Flo',
    window: (start: DateTime(2026, 5, 14, 8), end: DateTime(2026, 5, 14, 12)),
    today: DateTime(2026, 5, 13),
    use: (ask: _ask, name: null),
  );

  testWidgets('the review says what the booking uses, a line for each part', (
    tester,
  ) async {
    await _pump(
      tester,
      summary(),
      overrides: [
        bookingUseProvider(_ask).overrideWithValue(const [
          BookingUse(period: '2026-05', withinPlan: (used: 10, included: 10), chargedCents: 1500),
        ]),
      ],
    );
    expect(find.text('Within the plan: 10 of 10 half-days used'), findsOneWidget);
    expect(find.textContaining('Outside the plan: '), findsOneWidget);
    expect(find.byKey(const ValueKey('booking-charge-context')), findsNothing);
  });

  testWidgets(
    'an unread month says nothing of half-days, only how it is settled',
    (tester) async {
      await _pump(
        tester,
        summary(),
        overrides: [
          bookingUseProvider(_ask).overrideWithValue(null),
        ],
      );
      expect(
        find.textContaining('half-day'),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('booking-charge-context')),
        findsOneWidget,
      );
    },
  );
}
