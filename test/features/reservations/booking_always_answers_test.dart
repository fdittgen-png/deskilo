// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #663 — a booking attempt must END IN AN ANSWER: the reservation or
// check-in the member asked for, named and dated, or the reason it was
// refused. Never silence.
//
// Refusals were already explained everywhere (`bookingErrorText`, itself
// extracted because the switch had been pasted across four screens and
// drifted). SUCCESS was not. On the plan and in the Reserve hub the two
// most-used paths — an ordinary booking, and a walk-up check-in —
// completed with no message: the seat quietly changed colour once the
// data refreshed. On a slow connection, where the repaint lags the
// write, that is indistinguishable from nothing having happened, and the
// member's only recourse is to try again and risk booking twice.
import 'dart:io';

import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/reservations/domain/booking_success_text.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  AppFormat clockedFormat(String locale, [ClockPref clock = ClockPref.h24]) =>
      AppFormat(locale: locale, currencyCode: '', clock: clock);

  setUpAll(() async {
    for (final locale in ['en', 'fr', 'de']) {
      await initializeDateFormatting(locale);
    }
  });

  group('a period already over when booked is said to be recorded', () {
    // Field report: "Reserved 13: Wed, Oct 7 07:00–19:00." at 21:16,
    // and no trace of it anywhere — the period was over, so the booking
    // was kept as a past visit, and nothing said so.
    final start = DateTime(2026, 10, 7, 7);
    final end = DateTime(2026, 10, 7, 19);

    test('after the end: recorded, and why', () {
      for (final space in ['13', null]) {
        final text = bookingSuccessText(englishL10n, clockedFormat('en'),
            checkedIn: false,
            start: start,
            end: end,
            spaceName: space,
            now: DateTime(2026, 10, 7, 21, 16));
        expect(text, startsWith('Recorded'));
        expect(text, contains('already over'));
        expect(text, contains('19:00'));
      }
    });

    test('before the end, or with no clock, it is a reservation', () {
      for (final now in [DateTime(2026, 10, 7, 18, 59), null]) {
        final text = bookingSuccessText(englishL10n, clockedFormat('en'),
            checkedIn: false,
            start: start,
            end: end,
            spaceName: '13',
            now: now);
        expect(text, startsWith('Reserved 13'));
      }
    });
  });

  test('a 12-hour reader sees 2:30 PM, a 24-hour reader 14:30 (#3653)', () {
    String text(ClockPref clock) => bookingSuccessText(englishL10n, clockedFormat('en', clock),
        checkedIn: true,
        start: DateTime(2026, 10, 7, 9),
        end: DateTime(2026, 10, 7, 14, 30),
        spaceName: '13');
    expect(text(ClockPref.h12), contains('2:30'));
    expect(text(ClockPref.h12), contains('PM'));
    expect(text(ClockPref.h24), contains('14:30'));
    expect(text(ClockPref.h24), isNot(contains('PM')));
  });

  group('a check-in says when it runs until', () {
    test('names the space when there is one', () {
      final text = bookingSuccessText(
        englishL10n,
        clockedFormat('en'),
        checkedIn: true,
        start: DateTime(2026, 8, 26, 10, 13),
        end: DateTime(2026, 8, 26, 12),
        spaceName: 'A1',
      );
      expect(text, contains('A1'));
      expect(text, contains('12:00'),
          reason: 'the END is what a member checks against the clock');
    });

    test('drops the space cleanly when it is unknown or blank', () {
      for (final name in [null, '', '   ']) {
        final text = bookingSuccessText(
          englishL10n,
          clockedFormat('en'),
          checkedIn: true,
          start: DateTime(2026, 8, 26, 10),
          end: DateTime(2026, 8, 26, 12),
          spaceName: name,
        );
        expect(text, contains('12:00'));
        expect(text, isNot(contains('  ')),
            reason: 'a missing name must not leave a hole in the sentence');
        expect(text.trim(), isNotEmpty);
      }
    });

    test('a check-in does NOT lead with its start — it is happening now',
        () {
      final text = bookingSuccessText(
        englishL10n,
        clockedFormat('en'),
        checkedIn: true,
        start: DateTime(2026, 8, 26, 10, 13),
        end: DateTime(2026, 8, 26, 12),
        spaceName: 'A1',
      );
      expect(text, isNot(contains('10:13')));
    });
  });

  group('a reservation carries its date, because it may be for another day',
      () {
    test('a same-day window shows the date once and both times', () {
      final text = bookingSuccessText(
        englishL10n,
        clockedFormat('en'),
        checkedIn: false,
        start: DateTime(2026, 8, 27, 8),
        end: DateTime(2026, 8, 27, 12),
        spaceName: 'A1',
      );
      expect(text, contains('08:00'));
      expect(text, contains('12:00'));
      expect(text, contains('A1'));
      // "Thu, Aug 27" — the weekday is what makes a future booking
      // checkable at a glance.
      expect(text, contains('Aug 27'));
    });

    test('the walk-up that runs to midnight names BOTH days, so it cannot '
        'read as ending this morning', () {
      // #644 keeps a booking inside one day, and its end may be local
      // midnight — which formats as 00:00 and would look like the START
      // of the day it actually ends.
      final text = bookingSuccessText(
        englishL10n,
        clockedFormat('en'),
        checkedIn: false,
        start: DateTime(2026, 8, 26, 18),
        end: DateTime(2026, 8, 27),
        spaceName: 'A1',
      );
      expect(text, contains('Aug 26'));
      expect(text, contains('Aug 27'),
          reason: 'an 18:00 → 00:00 window spans two calendar dates; '
              'showing only the first makes the end ambiguous');
    });
  });

  test('the message is locale-aware, never a raw DateTime', () {
    final start = DateTime(2026, 8, 27, 8);
    final end = DateTime(2026, 8, 27, 12);
    for (final locale in ['en', 'fr', 'de']) {
      final text = bookingSuccessText(englishL10n, clockedFormat(locale),
          checkedIn: false, start: start, end: end, spaceName: 'A1');
      expect(text, isNot(contains('2026-08-27')),
          reason: 'a raw ISO timestamp is a HARD RULE violation');
      expect(text, isNot(contains('00:00:00.000')));
      expect(text.trim(), isNotEmpty);
    }
  });

  test('an UNINITIALISED locale still produces a usable message — the '
      'confirmation runs inside the success path and must never throw',
      () {
    // A throw here would be caught by the same try/catch that reports
    // refusals, so a booking that WORKED would be announced as failed.
    final text = bookingSuccessText(
      englishL10n,
      clockedFormat('zz-ZZ'),
      checkedIn: true,
      start: DateTime(2026, 8, 26, 10),
      end: DateTime(2026, 8, 26, 12),
      spaceName: 'A1',
    );
    expect(text, contains('12:00'));
    expect(text, contains('A1'));
  });

  group('the call sites actually answer', () {
    // Guards the property, not the wording: both screens must report a
    // success as well as a failure. A future edit that removes the
    // confirmation puts the silent path back, and this catches it —
    // it already did once, when the call sites moved to the shared
    // helper and this assertion still named the old symbol.
    // #687 — plan_screen.dart is DELETED; the hub inherited the whole
    // booking path, and the seat-ACTION half of it then moved into
    // ReserveSeatActions. The assertion follows the code: what matters
    // is that the path which BOOKS also speaks.
    test('the seat booking path announces success AND failure', () {
      // The path is split by concern (seat_tap/): what it sends and says in
      // one file, the refusal's sentence in the scope every action shares.
      const paths = [
        'lib/features/reservations/presentation/seat_tap/seat_booking_submit.dart',
        'lib/features/reservations/presentation/seat_tap/seat_action_scope.dart',
      ];
      final source = paths.map((p) => File(p).readAsStringSync()).join('\n');
      // announceBooking is the shared confirmation call — the screens reach
      // the message through it rather than building the string themselves, so
      // THAT is the token that proves the success path still speaks.
      expect(source, contains('announceBooking'),
          reason: '$paths must confirm a booking they made');
      expect(source, contains('bookingErrorText'),
          reason: '$paths must explain a booking they could not make');
      expect(
        File(paths.first).readAsStringSync(),
        contains('scope.errorText'),
        reason: 'the failure path maps the refusal through the scope',
      );
    });
  });
}
