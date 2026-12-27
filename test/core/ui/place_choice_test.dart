// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one part every form chooses a place with: what it shows of the plan, its search, one place and several, what a chosen
// place takes in, a place that left the plan, a read that takes time or fails, and a small phone with large text.
import 'dart:async';

import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/core/ui/place_choice/place_choice_field.dart';
import 'package:deskilo/core/ui/place_choice/place_tree.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/plan_places.dart';

const _rooms = {PlaceKind.level, PlaceKind.office, PlaceKind.desk};
final _en = lookupAppLocalizations(const Locale('en'));

Finder _key(String k) => find.byKey(ValueKey(k));

/// A form with [child] in it, over the places [places] gives.
Future<void> _pump(WidgetTester tester, Override places, Widget child, {Locale locale = const Locale('en')}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [places],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        home: Scaffold(body: SingleChildScrollView(padding: const EdgeInsets.all(16), child: child)),
      ),
    ),
  );
  await tester.pump();
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// A form that asks for one place and keeps what was chosen in [chosen].
class _One extends StatefulWidget {
  const _One({this.start, this.kinds = _rooms, this.none = 'Nowhere'});

  final PlaceRef? start;
  final Set<PlaceKind> kinds;
  final String? none;

  @override
  State<_One> createState() => _OneState();
}

class _OneState extends State<_One> {
  late PlaceRef? chosen = widget.start;

  @override
  Widget build(BuildContext context) => PlaceChoiceField(
    look: PlaceLineLook(keyPrefix: 'p', nameOf: (_) => 'Old attic'),
    label: 'Where',
    kinds: widget.kinds,
    chosen: chosen,
    noneLabel: widget.none,
    onChanged: (p) => setState(() => chosen = p?.ref),
  );
}

/// A form that asks for several places.
class _Several extends StatefulWidget {
  const _Several({this.start = const [], this.insideChosen = false});

  final List<PlaceRef> start;
  final bool insideChosen;

  @override
  State<_Several> createState() => _SeveralState();
}

class _SeveralState extends State<_Several> {
  late List<PlaceRef> chosen = widget.start;

  @override
  Widget build(BuildContext context) => PlacesChoiceField(
    look: const PlaceLineLook(keyPrefix: 'p'),
    label: 'What it covers',
    kinds: const {...PlaceKind.values},
    chosen: chosen,
    insideChosen: widget.insideChosen,
    onChanged: (all) => setState(() => chosen = all),
  );
}

PlaceRef? _one(WidgetTester tester) => tester.state<_OneState>(find.byType(_One)).chosen;
List<PlaceRef> _several(WidgetTester tester) => tester.state<_SeveralState>(find.byType(_Several)).chosen;

/// The tick of the line [key].
CheckboxListTile _tick(WidgetTester tester, String key) =>
    tester.widget(find.descendant(of: _key(key), matching: find.byType(CheckboxListTile)));

void main() {
  testWidgets('the plan is a tree under the field: the rooms are in sight, a table once its room is unfolded', (tester) async {
    await _pump(tester, planPlacesOfTest(oneSite), const _One());
    expect(find.text('Nowhere'), findsOneWidget, reason: 'nothing is chosen yet');
    expect(_key('p-search'), findsNothing);
    await _tap(tester, 'p');
    expect(_key('p-level-l-ground'), findsOneWidget);
    expect(_key('p-office-o-studio'), findsOneWidget);
    expect(_key('p-site-s-harbour'), findsNothing, reason: 'a single site is no line of its own');
    expect(_key('p-desk-d-big'), findsNothing);
    await _tap(tester, 'place-fold-o-studio');
    expect(_key('p-desk-d-big'), findsOneWidget);
    expect(find.text('Seat 1'), findsNothing, reason: 'a seat cannot be chosen here');
    await _tap(tester, 'place-fold-l-ground');
    expect(_key('p-office-o-studio'), findsNothing);
    await _tap(tester, 'place-fold-l-ground');
    await _tap(tester, 'p-desk-d-big');
    expect(_one(tester), bigTable);
    expect(find.text('Ground floor › Studio › Big table'), findsOneWidget);
    expect(_key('p-search'), findsNothing, reason: 'the choice is made: the tree closes');
  });

  testWidgets('an existing choice opens with its branch unfolded and marked, and can be none again', (tester) async {
    await _pump(tester, planPlacesOfTest(oneSite), const _One(start: bigTable));
    await _tap(tester, 'p');
    final line = tester.widget<ListTile>(find.descendant(of: _key('p-desk-d-big'), matching: find.byType(ListTile)));
    expect(line.selected, isTrue);
    await _tap(tester, 'p-none');
    expect(_one(tester), isNull);
    expect(find.text('Nowhere'), findsOneWidget);
  });

  testWidgets('a place that cannot be chosen stands above the ones that can, and only folds', (tester) async {
    await _pump(tester, planPlacesOfTest(twoSites), const _One(kinds: {PlaceKind.office}));
    await _tap(tester, 'p');
    expect(_key('p-site-s-mill'), findsOneWidget, reason: 'with two sites each is a line');
    await _tap(tester, 'p-level-l-mill');
    expect(_one(tester), isNull);
    expect(_key('p-office-o-shop'), findsNothing);
    await _tap(tester, 'p-level-l-mill');
    await _tap(tester, 'p-office-o-shop');
    expect(_one(tester), (kind: 'office', id: 'o-shop'));
    expect(find.text('Mill › Ground floor › Workshop'), findsOneWidget);
  });

  testWidgets('a hit of the search is shown with what it is part of; no hit is said', (tester) async {
    await _pump(tester, planPlacesOfTest(twoSites), const _One());
    await _tap(tester, 'p');
    await tester.enterText(_key('p-search'), 'big');
    await tester.pumpAndSettle();
    expect(_key('p-desk-d-big'), findsOneWidget);
    expect(find.text('Harbour › Ground floor › Studio'), findsOneWidget);
    expect(_key('p-office-o-lumiere'), findsNothing);
    await tester.enterText(_key('p-search'), 'cellar');
    await tester.pumpAndSettle();
    expect(find.text(_en.placeNoMatch), findsOneWidget);
    await tester.enterText(_key('p-search'), 'lumiere');
    await tester.pumpAndSettle();
    await _tap(tester, 'p-office-o-lumiere');
    expect(_one(tester), lumiere);
  });

  testWidgets('several places without those inside a chosen one: they are included and cannot be ticked', (tester) async {
    await _pump(tester, planPlacesOfTest(oneSite), const _Several(start: [bigTable]));
    expect(_tick(tester, 'p-desk-d-big').value, isTrue, reason: 'the branch of a chosen place is open at the start');
    await _tap(tester, 'p-office-o-studio');
    expect(_several(tester), [studio], reason: 'the tick inside it went');
    final table = _tick(tester, 'p-desk-d-big');
    expect((table.value, table.onChanged), (true, null));
    expect(find.text(_en.placeIncludedIn('Studio')), findsOneWidget);
    await _tap(tester, 'p-desk-d-big');
    expect(_several(tester), [studio]);
    await _tap(tester, 'p-office-o-studio');
    expect(_several(tester), isEmpty);
    expect(_tick(tester, 'p-desk-d-big').value, isFalse);
  });

  testWidgets('with the switch on, a place and one inside it are both ticked', (tester) async {
    await _pump(tester, planPlacesOfTest(oneSite), const _Several(start: [studio], insideChosen: true));
    await _tap(tester, 'p-level-l-ground');
    await _tap(tester, 'place-fold-o-studio');
    await _tap(tester, 'p-desk-d-big');
    expect(_several(tester), [studio, groundFloor, bigTable]);
    expect(find.text(_en.placeIncludedIn('Studio')), findsNothing);
  });

  testWidgets('a chosen place that left the plan stays chosen, says so and can be taken off', (tester) async {
    const old = (kind: 'office', id: 'o-old');
    await _pump(tester, planPlacesOfTest(oneSite), const _One(start: old, none: null));
    expect(find.text(_en.labelWithValue('Old attic', _en.placeOffPlan)), findsOneWidget);
    await _tap(tester, 'p');
    expect(_key('p-office-o-old'), findsOneWidget);
    expect(_one(tester), old);
    await tester.tap(find.byTooltip(_en.placeTakeOff));
    await tester.pumpAndSettle();
    expect(_one(tester), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(tester, planPlacesOfTest(oneSite), const _Several(start: [old, studio]));
    expect(find.text(_en.placeOffPlan), findsOneWidget);
    await tester.tap(find.byTooltip(_en.placeTakeOff));
    await tester.pumpAndSettle();
    expect(_several(tester), [studio]);
  });

  testWidgets('while the plan is read that is said, and a failed read has Try again', (tester) async {
    var answer = Completer<PlanPlaces>();
    final places = planPlacesProvider.overrideWith((ref) => answer.future);
    await _pump(tester, places, const _Several(start: [studio]));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    answer.completeError(StateError('no answer'));
    await tester.pump();
    await tester.pump();
    expect(_key('read-failure'), findsOneWidget);
    expect(find.text(_en.placeNoPlaces), findsNothing);
    expect(_several(tester), [studio], reason: 'a failed read changes no choice');
    answer = Completer()..complete(oneSite);
    await _tap(tester, 'p-retry');
    expect(_tick(tester, 'p-office-o-studio').value, isTrue);
  });

  testWidgets('without a plan that is said, with what to do', (tester) async {
    await _pump(tester, planPlacesOfTest(), const _Several());
    expect(find.text(_en.placeNoPlaces), findsOneWidget);
    expect(_key('p-search'), findsNothing);
  });

  testWidgets('each line says its kind and whether it is chosen, and works from the keyboard', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester, planPlacesOfTest(oneSite), const _Several(start: [studio]));
    expect(
      tester.getSemantics(find.descendant(of: _key('p-office-o-studio'), matching: find.byType(CheckboxListTile))),
      isSemantics(label: 'Studio\nRoom', hasCheckedState: true, isChecked: true, isFocusable: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(find.descendant(of: _key('p-level-l-first'), matching: find.byType(CheckboxListTile))),
      isSemantics(label: 'First floor\nFloor', hasCheckedState: true, isChecked: false),
    );
    // Tab goes from the search to the first line, the site; the space bar ticks it, and the room in it is taken in
    await tester.tap(_key('p-search'));
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();
    expect(_several(tester), [harbour]);
    semantics.dispose();
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('on a phone 320 wide with text twice as large all of it is reached: $locale', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(() {
        tester.view.reset();
        tester.platformDispatcher.clearAllTestValues();
      });
      const old = (kind: 'desk', id: 'd-old');
      await _pump(tester, planPlacesOfTest(twoSites), const _Several(start: [old, bigTable, seat1]), locale: locale);
      expect(tester.takeException(), isNull);
      for (final key in ['p-desk-d-big', 'p-office-o-shop', 'place-fold-d-big', 'p-desk-d-old']) {
        await tester.ensureVisible(_key(key));
        await tester.pump();
        expect(tester.getSize(_key(key)).height, greaterThanOrEqualTo(48), reason: key);
      }
      await tester.enterText(_key('p-search'), 'seat');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
