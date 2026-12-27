// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of choosing a place: the tree and its order, what a form allows, what a tick does to the ticks inside it, and
// what a search finds.
import 'package:deskilo/core/places/place_choice.dart';
import 'package:deskilo/core/places/plan_places.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/plan_places.dart';

const _rooms = {PlaceKind.level, PlaceKind.office, PlaceKind.desk};
const _all = {...PlaceKind.values};

/// The lines of [choice] as "depth name", all of them unfolded.
List<String> _tree(PlaceChoice choice) => [
  for (final l in choice.lines(open: (_) => true)) '${l.depth} ${l.place.name}${l.choosable ? '' : ' -'}',
];

void main() {
  test('the tree is the plan in its order: site, floors, rooms, tables, seats', () {
    expect(_tree(PlaceChoice(plan: twoSites, kinds: _all, chosen: const [])), [
      '0 Harbour', '1 Ground floor', '2 Studio', '3 Big table', '4 Seat 1', '2 Salle Lumière', '1 First floor',
      '0 Mill', '1 Ground floor', '2 Workshop',
    ]);
  });

  test('a single site is no line of its own, unless it can be chosen', () {
    expect(_tree(PlaceChoice(plan: oneSite, kinds: _rooms, chosen: const [])),
        ['0 Ground floor', '1 Studio', '2 Big table', '1 Salle Lumière', '0 First floor']);
    expect(_tree(PlaceChoice(plan: oneSite, kinds: const {PlaceKind.site, PlaceKind.level}, chosen: const [])),
        ['0 Harbour', '1 Ground floor', '1 First floor']);
  });

  test('what cannot be chosen is there only above what can', () {
    expect(_tree(PlaceChoice(plan: oneSite, kinds: const {PlaceKind.desk}, chosen: const [])),
        ['0 Ground floor -', '1 Studio -', '2 Big table']);
    final offered = PlaceChoice(plan: oneSite, kinds: _rooms, chosen: const [], offers: (p) => p.id == 'o-lumiere');
    expect(_tree(offered), ['0 Ground floor -', '1 Salle Lumière']);
  });

  test('a chosen place the form no longer offers is still shown, so that it can be taken off', () {
    final choice = PlaceChoice(plan: oneSite, kinds: const {PlaceKind.level}, chosen: const [seat1]);
    expect(_tree(choice), ['0 Ground floor', '1 Studio -', '2 Big table -', '3 Seat 1', '0 First floor']);
  });

  test('a folded place hides what is part of it', () {
    final choice = PlaceChoice(plan: oneSite, kinds: _rooms, chosen: const []);
    final lines = choice.lines(open: (p) => p.kind == PlaceKind.level);
    expect([for (final l in lines) (l.place.name, l.folds, l.open)], [
      ('Ground floor', true, true), ('Studio', true, false), ('Salle Lumière', false, false), ('First floor', false, false),
    ]);
  });

  test('the search holds the whole path, whatever the accents, and finds only what can be chosen', () {
    final choice = PlaceChoice(plan: twoSites, kinds: _rooms, chosen: const []);
    List<String> found(String words) => [for (final l in choice.found(words)) twoSites.fullPath(l.place)];
    expect(found('lumiere'), ['Harbour › Ground floor › Salle Lumière']);
    expect(found('ground mill'), ['Mill › Ground floor', 'Mill › Ground floor › Workshop']);
    expect(found('seat'), isEmpty, reason: 'a seat is not one of the kinds');
  });

  test('a chosen place takes in what is part of it, and the ticks inside it go', () {
    PlaceChoice of(List<PlaceRef> chosen) =>
        PlaceChoice(plan: oneSite, kinds: _all, chosen: chosen, insideChosen: false);
    expect(of(const [bigTable, lumiere, firstFloor]).toggled(groundFloor), [firstFloor, groundFloor]);
    final choice = of(const [groundFloor]);
    expect(choice.markOf(oneSite[seat1]!), PlaceMark.included);
    expect(choice.includedIn(oneSite[seat1]!)?.name, 'Ground floor');
    expect(choice.markOf(oneSite[firstFloor]!), PlaceMark.free);
    expect(choice.toggled(groundFloor), isEmpty);
    expect(of(const [groundFloor, studio]).markOf(oneSite[studio]!), PlaceMark.chosen, reason: 'it can be taken off');
  });

  test('where the switch is on, a place and one inside it are both chosen', () {
    final choice = PlaceChoice(plan: oneSite, kinds: _all, chosen: const [studio]);
    expect(choice.toggled(groundFloor), [studio, groundFloor]);
    expect(choice.markOf(oneSite[bigTable]!), PlaceMark.free);
  });

  test('a chosen place that left the plan stays chosen until it is taken off', () {
    const old = (kind: 'office', id: 'o-old');
    final choice = PlaceChoice(plan: oneSite, kinds: _all, chosen: const [old, studio], insideChosen: false);
    expect(choice.gone, [old]);
    expect(choice.toggled(groundFloor), [old, groundFloor]);
    expect(choice.toggled(old), [studio]);
  });
}
