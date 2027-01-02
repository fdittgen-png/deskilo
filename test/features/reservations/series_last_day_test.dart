// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Until Thursday" includes Thursday: the last day of a repeat is a day, and the booking of that day belongs to it
// whatever its hour, for a device in UTC and a business in Paris.
import 'package:deskilo/core/demo/data/reservations/demo_reservation_rules.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/reservations/domain/picked_time.dart';
import 'package:deskilo/features/reservations/domain/reservation_repository.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/time_scroller.dart' show pickChipTime;

void main() {
  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(WorkspaceTime.reset);

  // five Tuesdays at ten in Paris; the clocks go forward on 29 March and back on 25 October
  for (final (name, first, last) in [
    ('summer', DateTime.utc(2026, 3, 10, 9), DateTime.utc(2026, 4, 7, 8)),
    ('winter', DateTime.utc(2026, 10, 6, 8), DateTime.utc(2026, 11, 3, 9)),
  ]) {
    test('across the change to $name time the last day of a repeat is kept', () {
      final until = seriesLastStart(WorkspaceTime.at(last.year, last.month, last.day), first);
      expect(until.isBefore(last), isFalse, reason: 'counted by the clock of the business');
      expect(until.isBefore(first.add(const Duration(hours: 24 * 28))), isFalse, reason: 'counted by 24 hours');
      expect(WorkspaceTime.dateOf(until), DateTime(last.year, last.month, last.day));
    });

    test('across the change to $name time the Demo books every date at the same hour', () {
      final starts = [
        for (final window in demoSeriesWindows(
          first,
          first.add(const Duration(hours: 2)),
          SeriesPattern.weekly,
          seriesLastStart(WorkspaceTime.at(last.year, last.month, last.day), first),
        ))
          WorkspaceTime.wall(window.start),
      ];
      expect(starts, hasLength(5));
      expect({for (final start in starts) start.hour}, {10});
    });
  }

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
