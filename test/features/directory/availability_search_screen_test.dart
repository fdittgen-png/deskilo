// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 4 -- the availability search as the person sees it, on the Demo's answers: two comparable quoted offers
// with the cheaper named, a list price, an expired answer, a business that does not answer this search, and an
// incomplete search said as such.
import 'package:deskilo/core/demo/data/demo_availability.dart';
import 'package:deskilo/features/directory/application/availability_search.dart';
import 'package:deskilo/features/directory/domain/public_workspace.dart';
import 'package:deskilo/features/directory/presentation/availability_search_screen.dart';
import 'package:deskilo/features/directory/providers/availability_search_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _origin = 'https://demo.example.test';

PublicWorkspace _host(String id, String name) =>
    PublicWorkspace(id, _origin, '', {'name': name});

final _hosts = [
  _host('ws-1', 'Atelier du Marché'),
  _host('demo-quai', 'Le Quai'),
  _host('demo-zurich', 'Zürich Werkraum'),
  _host('demo-halles', 'Les Halles'),
  _host('demo-practice-garrigue', 'Cabinet Garrigue'),
];

Future<void> _pump(WidgetTester tester, {AvailabilityAsk? ask}) async {
  tester.view.physicalSize = const Size(900, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final container = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      ...standardTestOverrides(),
      availabilityAskProvider.overrideWithValue(
        ask ?? demoAvailabilityAsk(() => kTestNow),
      ),
    ],
  );
  addTearDown(container.dispose);
  container.read(availabilityHostsProvider.notifier).listed(_hosts);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AvailabilitySearchScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _searchTwoDays(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('availability-dates')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('20').first);
  await tester.tap(find.text('21').first);
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('availability-search')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'each business answers as itself: the cheaper comparable quote is named, the others say their outcome',
    (tester) async {
      await _pump(tester);
      await _searchTwoDays(tester);

      expect(find.textContaining('Cheapest'), findsOneWidget);
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.textContaining('Cheapest'),
            matching: find.byType(ListTile),
          ),
          matching: find.text('Le Quai'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('availability-host-demo-halles')),
          matching: find.text('Answer expired: search again'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(
            const ValueKey('availability-host-demo-practice-garrigue'),
          ),
          matching: find.text('Does not answer this search'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('availability-host-demo-zurich')),
          matching: find.text('Available, list price'),
        ),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('availability-incomplete')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('availability-none')), findsNothing);
    },
  );

  testWidgets(
    'a business that does not answer makes the search incomplete, never "no results"',
    (tester) async {
      final demo = demoAvailabilityAsk(() => kTestNow);
      await _pump(
        tester,
        ask: (host, q) => host.id == 'demo-quai'
            ? Future.error(StateError('offline'))
            : demo(host, q),
      );
      await _searchTwoDays(tester);

      expect(
        find.text('1 business did not answer: this search is incomplete.'),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('availability-host-demo-quai')),
          matching: find.text('Did not answer'),
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'with no business listed, the page says to search the directory first',
    (tester) async {
      tester.view.physicalSize = const Size(900, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          retry: (_, _) => null,
          overrides: standardTestOverrides(),
          child: const MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: AvailabilitySearchScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Search the directory first'), findsOneWidget);
      expect(find.byKey(const ValueKey('availability-search')), findsNothing);
    },
  );
}
