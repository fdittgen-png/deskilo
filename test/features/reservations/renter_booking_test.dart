// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A place rented out, as whoever rents it meets it: no cancel, no change, no move and no repeat, and one sentence that the
// business changes or ends it. Beside it their own booking, which keeps every act, and the same rental at the desk, which
// cancels it and does nothing else.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_booking_refusal.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/presentation/widgets/check_in_sheets.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/booking_error_text.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _now = kTestNow;
const _me = Member(id: 'm-lea', workspaceId: 'ws-1', userId: 'u-lea', isAdmin: false, isOwner: false, status: MemberStatus.active);

/// A seat booked for [memberId] in five days, [rented] out or not.
Reservation _booking({required bool rented, String memberId = 'm-lea'}) => Reservation(
  id: 'r-1',
  workspaceId: 'ws-1',
  seatId: 's-1',
  memberId: memberId,
  startsAt: _now.add(const Duration(days: 5)),
  endsAt: _now.add(const Duration(days: 5, hours: 4)),
  status: ReservationStatus.reserved,
  rented: rented,
);

/// Shows the sheet of [booking] to Lea, who holds [rights] and runs the desk when [desk] is set.
Future<void> _pump(
  WidgetTester tester,
  Reservation booking, {
  bool desk = false,
  Set<WorkspacePermission> rights = const {},
}) async {
  await pumpApp(
    tester,
    Scaffold(body: ReservationDetailSheet(reservation: booking)),
    overrides: [
      ...standardTestOverrides(),
      myMemberProvider.overrideWith((ref) async => _me),
      actsForReservationsProvider.overrideWithValue(desk),
      myPermissionsProvider.overrideWithValue(rights),
    ],
  );
  await tester.pumpAndSettle();
}

/// The acts the sheet offers, by the names of their buttons.
Set<String> _acts() => {
  for (final act in ['edit', 'cancel', 'change-place'])
    if (find.byKey(ValueKey('reservation-$act')).evaluate().isNotEmpty) act,
};

void main() {
  testWidgets('whoever rents a place is told that the business changes or ends it', (tester) async {
    await _pump(tester, _booking(rented: true));
    expect(_acts(), isEmpty);
    expect(find.text(_en.bookingRentedByBusiness), findsOneWidget);
  });

  testWidgets('their own booking beside it keeps every act', (tester) async {
    await _pump(tester, _booking(rented: false));
    expect(_acts(), {'edit', 'cancel', 'change-place'});
    expect(find.text(_en.bookingRentedByBusiness), findsNothing);
  });

  testWidgets('the desk cancels a rental, its own too, and does nothing else to it', (tester) async {
    for (final memberId in ['m-other', 'm-lea']) {
      await _pump(tester, _booking(rented: true, memberId: memberId), desk: true);
      expect(_acts(), {'cancel'}, reason: memberId);
      expect(find.text(_en.bookingRentedByBusiness), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('whoever manages the billing cancels a rental of their own', (tester) async {
    await _pump(tester, _booking(rented: true), rights: const {WorkspacePermission.manageBilling});
    expect(_acts(), {'cancel'});
  });

  testWidgets('the sheet of their own seat on the plan says the same and offers no cancel', (tester) async {
    for (final rented in [true, false]) {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showMySeatSheet(
                context,
                seat: Seat(
                  id: 's-1',
                  workspaceId: 'ws-1',
                  deskId: 'd-1',
                  name: 'A1',
                  x: 0,
                  y: 0,
                  orientation: SeatOrientation.values.first,
                  chair: '',
                  amenities: const [],
                ),
                mine: _booking(rented: rented),
                now: _now,
                cancellable: !rented,
                deletionRequestable: false,
              ),
              child: const Text('open'),
            ),
          ),
        ),
        overrides: standardTestOverrides(),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text(_en.bookingRentedByBusiness), rented ? findsOneWidget : findsNothing);
      expect(find.byIcon(Icons.cancel_outlined), rented ? findsNothing : findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  test('the refusal reads as the same sentence, and a refused move keeps its own', () {
    String words(String? details) =>
        bookingErrorText(_en, demoBookingRefusal(message: 'no', code: DkCode.dkk46, details: details), 'fallback');
    expect(words('{"reason": "business_changes"}'), _en.bookingRentedByBusiness);
    expect(words(null), _en.bookingRentedKeepsPlace);
  });
}
