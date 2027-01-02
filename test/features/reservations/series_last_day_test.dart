// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Until Thursday" includes Thursday: the last day of a repeat is a day, and the booking of that day belongs to it
// whatever its hour, for a device in UTC and a business in Paris.
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/time_scroller.dart' show pickChipTime;

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  for (final (name, month, offset) in [('January', 1, 1), ('July', 7, 2)]) {
    /// Opens the sheet for 14:00 to 16:00 in Paris on the first of the month, repeated every day.
    Future<BookingChoice? Function()> openDaily(WidgetTester tester) async {
      BookingChoice? choice;
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => choice = await Navigator.of(context).push(
                MaterialPageRoute<BookingChoice>(
                  builder: (_) => Scaffold(
                    body: BookingSheet(
                      seatName: 'Seat 4',
                      start: DateTime.utc(2026, month, 1, 14 - offset),
                      initialEnd: DateTime.utc(2026, month, 1, 16 - offset),
                      cap: null,
                      capped: false,
                      walkUp: false,
                    ),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('booking-more-options')));
      await tester.tap(find.byKey(const ValueKey('booking-more-options')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Does not repeat').last);
      await tester.tap(find.text('Does not repeat').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text(englishL10n.repeatDaily).last);
      await tester.pumpAndSettle();
      return () => choice;
    }

    /// Confirms the sheet and gives the last moment of the series in Paris.
    Future<DateTime> confirm(WidgetTester tester, BookingChoice? Function() choice) async {
      await tester.tap(find.byKey(const ValueKey('booking-confirm')));
      await tester.pumpAndSettle();
      return WorkspaceTime.wall(choice()!.until!);
    }

    testWidgets('$name: the last day that is picked is booked', (tester) async {
      final choice = await openDaily(tester);
      final tile = find.byKey(const ValueKey('booking-sheet-parts-list-tile-2'));
      await tester.ensureVisible(tile);
      await tester.tap(tile);
      await tester.pumpAndSettle();
      await tester.tap(find.text('15').last);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      final until = await confirm(tester, choice);
      expect((until.month, until.day), (month, 15));
      expect(until.hour, greaterThanOrEqualTo(14), reason: 'the booking of that day begins at two');
    });

    testWidgets('$name: the last day that is proposed is booked, also after a later start', (tester) async {
      final choice = await openDaily(tester);
      await tester.ensureVisible(find.byKey(const ValueKey('booking-from-tile')));
      await pickChipTime(tester, 'booking-from-tile', hour: '20', minute: '00');
      final until = await confirm(tester, choice);
      expect((until.month, until.day), (month, 29));
      expect(until.hour, greaterThanOrEqualTo(20));
    });
  }
}
