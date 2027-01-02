// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's classes as its people meet them: whoever books reads what a class costs or that their pass covers it, and
// the owner finds the places nobody paid for on What needs you, with the sum its rosters show.
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_history_seed.dart';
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
      Finder line(String id) => find.byKey(ValueKey(id));
      bool says(String id, String price) =>
          tester.any(find.descendant(of: line(id), matching: find.text(price)));

      final prices = container
          .read(classPricesProvider(demoStudioSpaceId))
          .value!;
      // of a class the owner has a place in, the line says that instead
      final covered = [
        for (final price in prices.values)
          if (price.covered &&
              tester.any(
                find.descendant(
                  of: line(price.sessionId),
                  matching: find.byKey(
                    ValueKey('session-book-${price.sessionId}'),
                  ),
                ),
              ))
            price.sessionId,
      ];
      expect(covered, isNotEmpty);
      expect(
        covered.where((id) => !says(id, 'Covered by your pass')),
        isEmpty,
      );
      // the workshop no pass covers; Studio Brighton charges no VAT, so no VAT is said
      expect(says(demoInversionsNext(demoDateOf(demoSeedNow)).sessionId, '£25.00'), isTrue);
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
      router.go('/attention');
      await _settle(tester);
      // the one of its course, whole and once, and the classes of the coming fortnight that no pass pays for: as many as
      // the years behind the studio say, for what their rosters show
      final port = container.read(sessionRosterPortProvider);
      final unpaid = [
        for (final c in demoStudioHistory(demoSeedNow).coming)
          if (c.waiting == null && c.paidBy == null) c,
      ];
      final owed = [
        for (final id in {for (final c in unpaid) c.held.id})
          for (final RosterPlace(:payment) in (await port.roster(demoStudioSpaceId, id)).openPlaces) payment!.openMinor!,
      ];
      expect((owed.length, owed.fold(0, (a, b) => a + b)), (unpaid.length, 15400));
      expect(owed, hasLength(12));
      expect(find.text('13 classes, courses or appointments open, £244.00'), findsOneWidget);
      expect(
        {
          for (final o in await container.read(
            openPlacesProvider(demoStudioSpaceId).future,
          ))
            (o.currency, o.places, o.openMinor),
        },
        {('GBP', 13, 24400)},
      );
    },
  );

  testWidgets(
    'in the reference business the sum is the one the rosters of today show',
    (tester) async {
      final (_, container, _) = await openDemoSpaceAsOwner(
        tester,
        space: 'home',
        size: const Size(1440, 2400),
      );
      final port = container.read(sessionRosterPortProvider);
      final open = [
        for (final s in demoSessionRosters(demoSeedNow).sessions)
          for (final RosterPlace(:payment) in (await port.roster(
            demoFirstSpaceId,
            demoTodayClassId(s.sessionId, s.startsAt),
          )).openPlaces)
            payment!.openMinor!,
      ];
      expect((open.length, open.fold(0, (a, b) => a + b)), (3, 5300));
      final sums = await container.read(openPlacesProvider(demoFirstSpaceId).future);
      expect([for (final o in sums) (o.currency, o.places, o.openMinor)], [('EUR', 3, 5300)]);
    },
  );
}
