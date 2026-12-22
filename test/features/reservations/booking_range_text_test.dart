// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Booking ranges as humans read them (field report: a full-day booking
// showed as '00:00 – 00:00') and the repetition modality (0034).
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/plan/domain/half_day_windows.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_range_text.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/reserve_view.dart';
import '../../helpers/screens/reserve_hub.dart' show pumpHub;
import '../../helpers/test_clock.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_GB'));
  tearDown(WorkspaceTime.reset);

  group('bookingRangeText', () {
    final day = DateTime(2026, 7, 21);

    test('a full-day window reads Full day — never 00:00 – 00:00', () {
      WorkspaceTime.install('Europe/Paris');
      final w = HalfDayWindows.fullDay(day);
      expect(bookingRangeText(null, const AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24), englishL10n, w.start, w.end), 'Full day');
    });

    test('the halves carry their names and the configured working hours '
        '(#446 defaults)', () {
      WorkspaceTime.install('Europe/Paris');
      final am = HalfDayWindows.morning(day);
      final pm = HalfDayWindows.afternoon(day);
      expect(bookingRangeText(null, const AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24), englishL10n, am.start, am.end),
          'Morning · 08:00 – 12:00');
      expect(bookingRangeText(null, const AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24), englishL10n, pm.start, pm.end),
          'Afternoon · 12:00 – 17:00');
    });

    test('free ranges read from–to; an exact next-midnight end reads '
        '24:00', () {
      final nine = DateTime(2026, 7, 21, 9);
      final eleven = DateTime(2026, 7, 21, 11);
      expect(bookingRangeText(null, const AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24), englishL10n, nine, eleven), '09:00 – 11:00');
      expect(
        bookingRangeText(null, const AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24), englishL10n, nine, DateTime(2026, 7, 22)),
        '09:00 – 24:00',
      );
    });

    // The text of a window of the business in Paris, read in British English: the days first, as the times.
    String paris(DateTime start, DateTime end) {
      WorkspaceTime.install('Europe/Paris');
      return bookingRangeText(
        null, const AppFormat(locale: 'en_GB', currencyCode: 'EUR', clock: ClockPref.h24), englishL10n, start, end);
    }

    test('a month prints both dates with their times', () {
      expect(
        paris(DateTime.utc(2026, 12, 22, 11, 31), DateTime.utc(2027, 1, 22, 11, 31)),
        '22 Dec 2026, 12:31 – 22 Jan 2027, 12:31',
      );
    });

    test('whole days print dates only, the last day included', () {
      expect(
        paris(DateTime.utc(2026, 12, 21, 23), DateTime.utc(2026, 12, 24, 23)),
        '22 Dec 2026 – 24 Dec 2026',
      );
    });

    test('one day keeps its times, whichever day the instants are on in UTC', () {
      expect(paris(DateTime.utc(2026, 12, 21, 23, 30), DateTime.utc(2026, 12, 22, 9)), '00:30 – 10:00');
      expect(paris(DateTime.utc(2026, 12, 22, 8), DateTime.utc(2026, 12, 22, 23)), '09:00 – 24:00');
    });

    test('a window over midnight prints both dates; an end at midnight belongs to the day before', () {
      expect(
        paris(DateTime.utc(2026, 12, 22, 21), DateTime.utc(2026, 12, 23, 1)),
        '22 Dec 2026, 22:00 – 23 Dec 2026, 02:00',
      );
      expect(
        paris(DateTime.utc(2026, 12, 22, 21), DateTime.utc(2026, 12, 23, 23)),
        '22 Dec 2026, 22:00 – 23 Dec 2026, 24:00',
      );
    });

    test('a day in front of the window stands there once: a window with dates of its own goes without', () {
      WorkspaceTime.install('Europe/Paris');
      String withDay(DateTime end) => bookingDayAndRangeText(
        null, const AppFormat(locale: 'en_GB', currencyCode: 'EUR', clock: ClockPref.h24), englishL10n,
        day: 'Tue 22 Dec', start: DateTime.utc(2026, 12, 22, 8), end: end);
      expect(withDay(DateTime.utc(2026, 12, 22, 10)), 'Tue 22 Dec · 09:00 – 11:00');
      expect(withDay(DateTime.utc(2026, 12, 23, 10)), '22 Dec 2026, 09:00 – 23 Dec 2026, 11:00');
    });
  });

  group('repeatLabelText', () {
    test('stored patterns get their labels; unknown stays generic', () {
      expect(repeatLabelText(englishL10n, 'daily'), 'Every day');
      expect(repeatLabelText(englishL10n, 'weekdays'), 'Every weekday');
      expect(repeatLabelText(englishL10n, 'weekly'), 'Weekly');
      expect(repeatLabelText(englishL10n, null), 'Recurring booking');
    });
  });

  testWidgets('the detail sheet shows the date, the labeled window and '
      'the repetition modality', (tester) async {
    WorkspaceTime.install('Europe/Berlin');
    final now = kTestNow;
    final today = DateTime(now.year, now.month, now.day);
    final window = HalfDayWindows.fullDay(today);
    await pumpHub(tester, seed: [
      Reservation(
        id: 'res-own',
        workspaceId: 'ws-1',
        seatId: 'seat-4',
        memberId: 'member-1',
        seriesId: 'series-1',
        seriesPattern: 'weekly',
        startsAt: window.start,
        endsAt: window.end,
        status: ReservationStatus.reserved,
      ),
    ]);

    await pickReserveView(tester, 'day');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('timeline-block-res-own')));
    await tester.pumpAndSettle();

    // Period, never 00:00 – 00:00…
    expect(find.textContaining('Full day'), findsOneWidget);
    expect(find.textContaining('00:00 – 00:00'), findsNothing);
    // …and how it repeats.
    expect(find.byType(ReservationDetailSheet), findsOneWidget);
    expect(find.text('Weekly'), findsOneWidget);
  });
}
