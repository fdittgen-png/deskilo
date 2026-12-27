// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the cost of a purchase line belongs, chosen in the tree of the plan: a site, a floor or a room, or no place. What the
// line keeps of it is the kind, the id and the name, as before the tree.
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_place_field.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/plan_places.dart';

final _en = lookupAppLocalizations(const Locale('en'));

Finder _key(String k) => find.byKey(ValueKey(k));

/// The field over [plan], starting with [value]; every choice is added to the list returned.
Future<List<PurchasePlace?>> _pump(WidgetTester tester, PlanPlaces plan, PurchasePlace? value) async {
  final given = <PurchasePlace?>[];
  var now = value;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [planPlacesOfTest(plan)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => PurchasePlaceField(
                fieldKey: 'place',
                value: now,
                onChanged: (p) => setState(() => given.add(now = p)),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  return given;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pump();
}

void main() {
  testWidgets('a site, a floor or a room is given as its kind, id and name; tables are not offered', (tester) async {
    final given = await _pump(tester, oneSite, null);
    expect(find.text(_en.purchasesPlaceNone), findsOneWidget);
    await _tap(tester, 'place');
    expect(_key('place-desk-d-big'), findsNothing);
    await _tap(tester, 'place-office-o-studio');
    await _tap(tester, 'place');
    await _tap(tester, 'place-site-s-harbour');
    await _tap(tester, 'place');
    await _tap(tester, 'place-none');
    expect([for (final p in given) p == null ? null : (p.kind, p.id, p.name)], [
      ('office', 'o-studio', 'Studio'),
      ('site', 's-harbour', 'Harbour'),
      null,
    ]);
  });

  testWidgets('a saved line opens with its place, and with its name when the place left the plan', (tester) async {
    await _pump(tester, oneSite, const PurchasePlace(kind: 'office', id: 'o-studio', name: 'Studio'));
    expect(find.text('Ground floor › Studio'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, oneSite, const PurchasePlace(kind: 'office', id: 'o-old', name: 'Old workshop'));
    expect(find.textContaining('Old workshop'), findsOneWidget);
  });

  testWidgets('a business without sites and plan is not asked', (tester) async {
    await _pump(tester, PlanPlaces(const []), null);
    expect(_key('place'), findsNothing);
  });
}
