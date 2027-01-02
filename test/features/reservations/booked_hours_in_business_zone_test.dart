// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours a person reads are those of the business: every instant here is in UTC, as a device in UTC and the server
// hand it over, while the business is in Paris, one hour ahead in January and two in July.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/domain/booking_success_text.dart';
import 'package:deskilo/features/reservations/domain/space_act.dart';
import 'package:deskilo/features/reservations/presentation/widgets/space_act_form.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(initializeDateFormatting);
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  for (final (name, month, offset) in [('January', 1, 1), ('July', 7, 2)]) {
    /// The instant at which the clock in Paris shows [hour]:[minute] on the 14th.
    DateTime paris(int hour, [int minute = 0]) => DateTime.utc(2026, month, 14, hour - offset, minute);

    test('$name: the confirmation names the booked hours', () {
      String said({required bool checkedIn}) => bookingSuccessText(
        englishL10n,
        const AppFormat(locale: 'en_GB', currencyCode: 'EUR'),
        checkedIn: checkedIn,
        start: paris(13, 30),
        end: paris(17),
        spaceName: 'Seat 4',
      );
      expect(said(checkedIn: false), contains('13:30–17:00'));
      expect(said(checkedIn: true), contains('17:00'));
    });

    test('$name: the confirmation names the day of the business', () {
      // just after midnight in Paris it is still the day before in UTC
      final text = bookingSuccessText(
        englishL10n,
        const AppFormat(locale: 'en_GB', currencyCode: 'EUR'),
        checkedIn: false,
        start: paris(0, 15),
        end: paris(1, 15),
      );
      expect(text, allOf(contains('14'), isNot(contains('13')), contains('00:15–01:15')));
    });

    testWidgets('$name: the wall tablet shows the booked hours and its time picker keeps them', (tester) async {
      late SpaceActChoice chosen;
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en', 'GB'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SpaceActForm(
                granularity: BookingGranularity.flexible,
                clock: FixedClock(paris(10)),
                footer: (context, choice) {
                  chosen = choice;
                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final start = find.byKey(const ValueKey('space-act-period-start'));
      expect(find.descendant(of: start, matching: find.textContaining('10:00')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('space-act-reserve')));
      await tester.pumpAndSettle();
      final before = chosen;
      await tester.tap(find.byKey(const ValueKey('space-act-period-end')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(chosen.end.isAtSameMomentAs(before.end), isTrue, reason: 'opening the picker changes nothing');
    });
  }
}
