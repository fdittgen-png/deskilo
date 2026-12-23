// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Booking for a person without an account: they cannot confirm it, so the
// button reserves and the notice says who it is reserved for.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../helpers/screens/book_for_others.dart' show pumpPlanWithRoster;
import '../../helpers/screens/plan_screen.dart' show seatCenter;

void main() {
  testWidgets('for a person without an account the seat is reserved at once',
      (tester) async {
    final env = await pumpPlanWithRoster(tester, anaHasAccount: false);

    await tester.tapAt(seatCenter(tester));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const ValueKey('booking-for-member')));
    await tester.tap(find.byKey(const ValueKey('booking-for-member')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana Lima').last);
    await tester.pumpAndSettle();

    expect(find.text('Send for confirmation'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Reserve'));
    await tester.pumpAndSettle();

    expect(env.reservations.bookedForOthers.single.subjectMemberId, 'member-2');
    expect(find.text('Reserved for Ana Lima.'), findsOneWidget);
  });
}
