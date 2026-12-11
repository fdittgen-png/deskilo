// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4849 -- every control on the booking sheet and the list row has its own
// name: the mode choice is not a second "Reserve" beside the action, and the
// compact rating button (it shows only "–" or the average) is named for a
// screen reader.
import 'package:deskilo/core/demo/data/place_feedback_repository.dart';
import 'package:deskilo/features/reservations/domain/place_feedback.dart';
import 'package:deskilo/features/reservations/presentation/widgets/booking_sheet_parts.dart';
import 'package:deskilo/features/reservations/presentation/widgets/place_feedback_bar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('the mode choice is not named Reserve', (tester) async {
    await pumpApp(tester, Scaffold(body: BookingModeSelector(walkUp: false, onChanged: (_) {})));
    await tester.pumpAndSettle();
    expect(find.text('Reserve'), findsNothing);
    expect(find.text('Reserve a time'), findsOneWidget);
    expect(find.text('Check in now'), findsOneWidget);
  });

  testWidgets('the compact rating button has a name and its rating', (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpApp(tester, const Scaffold(body: PlaceFeedbackChip(kind: PlaceKind.seat, id: 's1')),
        overrides: [...standardTestOverrides(placeFeedback: FakePlaceFeedbackRepository())]);
    await tester.pumpAndSettle();
    expect(find.text('–'), findsOneWidget);
    expect(
      tester.getSemantics(find.byKey(PlaceFeedbackChip.rateKey('s1'))),
      isSemantics(label: 'Rate this place', value: 'No rating yet', isButton: true, hasTapAction: true),
    );
    semantics.dispose();
  });
}
