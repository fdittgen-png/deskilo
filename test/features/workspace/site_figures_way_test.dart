// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ways to the figures of the sites through the real app with the Demo: the entry of the reporting, the line on the page
// of a site, and who has neither and is refused at the address too.
import 'package:deskilo/app/router.dart';
import 'package:deskilo/app/search_wiring.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/features/workspace/presentation/screens/site_figures_page.dart';
import 'package:deskilo/features/workspace/presentation/widgets/cost_allocation_editor.dart';
import 'package:deskilo/features/workspace/providers/site_figures_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/place_page_host.dart';

/// The entry of the menu, with its group opened.
Future<Finder> _entry(WidgetTester tester) async {
  final group = find.byWidgetPredicate(
    (w) => switch (w.key) {
      PageStorageKey<String>(:final value) => value.startsWith('drawer-group-reporting-'),
      _ => false,
    },
  );
  final entry = find.byKey(const ValueKey('drawer-site-figures'), skipOffstage: false);
  if (entry.evaluate().isEmpty && group.evaluate().isNotEmpty) {
    await tester.ensureVisible(group);
    await tester.tap(find.descendant(of: group, matching: find.byType(ListTile)).first);
    await tester.pumpAndSettle();
  }
  return entry;
}

void main() {
  testWidgets('the owner of a business with two sites opens the page from the reporting', (tester) async {
    await openPlaceDemo(tester, '/calendar');
    await pressOnPlace(tester, await _entry(tester));
    expect(placeAddress(tester), Routes.siteFigures);
    expect(find.byKey(const ValueKey('site-figures-table')), findsOneWidget);
    expect(find.text('Garage Saint-Jean'), findsWidgets);
    // and the search finds it by an everyday word
    final page = tester.element(find.byType(SiteFiguresPage));
    final ref = page as WidgetRef;
    final found = searchOffers(page, ref, ref.read(routerProvider), later: () => null, appRef: ref).fixed;
    final offer = found.singleWhere((o) => o.result.id == 'page:drawer-site-figures');
    expect(offer.words, contains('compare locations'));
  });

  testWidgets('the page of a site has the way, the page of a room has not', (tester) async {
    final app = await openPlaceDemo(tester, '/calendar');
    final places = (await app.read(planPlacesProvider.future)).all;
    final way = find.byKey(const ValueKey('place-site-figures'));
    await goToPlace(tester, Routes.place('office', places.firstWhere((p) => p.kind == PlaceKind.office).id));
    expect(way, findsNothing);
    await goToPlace(tester, Routes.place('site', places.firstWhere((p) => p.kind == PlaceKind.site).id));
    await pressOnPlace(tester, way);
    expect(placeAddress(tester), Routes.siteFigures);
  });

  testWidgets('what is not placed leads to the form that places it', (tester) async {
    await openPlaceDemo(tester, Routes.siteFigures);
    await pressOnPlace(tester, find.byKey(const ValueKey('site-figures-fix-costs')));
    expect(find.byType(CostAllocationRulesDialog), findsOneWidget);
    await escapeFromPlace(tester);
    expect(placeAddress(tester), Routes.siteFigures);
    await pressOnPlace(tester, find.byKey(const ValueKey('site-figures-fix-goods')));
    expect(placeAddress(tester), Routes.stockPlaces);
  });

  testWidgets('a member finds no entry, and the address does not open for them', (tester) async {
    await openPlaceDemo(tester, Routes.siteFigures, persona: DemoPersona.member);
    expect(placeAddress(tester), isNot(Routes.siteFigures));
    expect(await _entry(tester), findsNothing);
  });

  testWidgets('a business with one site has no entry, and its address says there is nothing to compare', (tester) async {
    final app = await openPlaceDemo(tester, Routes.siteFigures);
    expect(await _entry(tester), findsOneWidget);
    await app.read(workspaceRepositoryProvider).deleteSite('demo-site-garage');
    app.invalidate(sitesProvider);
    await tester.pumpAndSettle();
    expect(app.read(siteFiguresOpenProvider), isNotEmpty);
    expect(placeAddress(tester), Routes.siteFigures);
    expect(find.byKey(const ValueKey('site-figures-none')), findsOneWidget);
    expect(await _entry(tester), findsNothing);
  });
}
