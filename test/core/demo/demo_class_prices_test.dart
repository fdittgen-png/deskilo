// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's classes as its people meet them: whoever books reads what a class costs or that their pass covers it, and
// the owner finds the places nobody paid for on What needs you, with the sum its rosters show.
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/class_price_providers.dart';
import 'package:deskilo/features/sessions/providers/open_places_providers.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

/// Lets the Demo's reads settle: a page that shows progress never does.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  testWidgets(
    'whoever books reads the price of a class, or that their pass covers it',
    (tester) async {
      final (_, container, router) = await openDemoSpaceAsOwner(
        tester,
        space: 'studio',
        size: const Size(1440, 4000),
      );
      router.go('/sessions/book');
      await _settle(tester);
      String? said(String id) {
        final line = find.byKey(ValueKey('session-price-$id'));
        return tester.any(line) ? tester.widget<Text>(line).data : null;
      }

      final prices = container
          .read(classPricesProvider(demoStudioSpaceId))
          .value!;
      final covered = prices.values
          .where((p) => p.covered)
          .map((p) => said(p.sessionId))
          .nonNulls;
      expect(covered, isNotEmpty);
      expect(covered, everyElement('Covered by your pass'));
      // the workshop no pass covers; Studio Brighton charges no VAT, so no VAT is said
      expect(said('demo-session-inversions'), '£25.00');
    },
  );

  testWidgets(
    'the owner finds the places nobody paid for, with the sum the rosters show',
    (tester) async {
      final (_, container, router) = await openDemoSpaceAsOwner(
        tester,
        space: 'studio',
        size: const Size(1440, 2400),
      );
      final port = container.read(sessionRosterPortProvider);
      final open = [
        for (final name in ['yoga', 'pilates', 'barre', 'stretch'])
          for (final RosterPlace(:payment) in (await port.roster(
            demoStudioSpaceId,
            'demo-roster-session-$name',
          )).openPlaces)
            payment!.openMinor!,
      ];
      expect((open.length, open.fold(0, (a, b) => a + b)), (3, 5300));
      router.go('/attention');
      await _settle(tester);
      expect(find.text('3 class places open, €53.00'), findsOneWidget);
      // and the one place in the studio's course that is still owed, in the studio's own money
      expect(find.textContaining('£90.00'), findsOneWidget);
      expect(
        {
          for (final o in await container.read(
            openPlacesProvider(demoStudioSpaceId).future,
          ))
            (o.currency, o.places, o.openMinor),
        },
        {('EUR', 3, 5300), ('GBP', 1, 9000)},
      );
    },
  );
}
