// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the setup pages say: each choice of the booking times has its own
// sentence, and the question for a reason names the day.
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/features/plan/presentation/widgets/setup_places_step.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/presentation/screens/availability_actions.dart';
import 'package:deskilo/features/workspace/presentation/screens/availability_sections.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  test('each way to book is explained by its own sentence, in five languages', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final said = {for (final g in BookingGranularity.values) granularityHint(l10n, g)};
      expect(said, hasLength(BookingGranularity.values.length), reason: '$locale');
    }
    final en = lookupAppLocalizations(const Locale('en'));
    expect(granularityHint(en, BookingGranularity.flexible), startsWith('Free time range:'));
    expect(granularityHint(en, BookingGranularity.minutes60), contains('60 minutes'));
  });

  testWidgets('without templates the places step names no button to start from one', (tester) async {
    for (final on in [true, false]) {
      await pumpApp(
        tester,
        SetupPlacesStep(key: ValueKey(on), sites: const {}, libraryOn: on),
        overrides: standardTestOverrides(floorPlan: FakeFloorPlanRepository()),
      );
      await tester.pumpAndSettle();
      final named = find.textContaining('start from a template');
      expect(named, on ? findsOneWidget : findsNothing);
      expect(find.byKey(const ValueKey('setup-places-template')), on ? findsOneWidget : findsNothing);
    }
  });

  testWidgets('the question for the reason of a closing day names the day', (tester) async {
    await pumpApp(tester, ReasonDialog(day: DateTime(2027, 5, 14)));
    await tester.pumpAndSettle();
    expect(find.textContaining('14'), findsOneWidget);
    expect(find.textContaining('2027'), findsOneWidget);
  });
}
