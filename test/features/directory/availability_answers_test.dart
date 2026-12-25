// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the businesses answered to a search for a free place, as a page of Me shows it (#2833, #5540).
//
// Invariants:
// - Prices that can be compared stand one under the other, the least to pay first, what comes on top counted in, and
//   the first is named the cheapest.
// - A price that cannot be compared stands after them and says why; however low, it is never named the cheapest.
// - A price is its business's through the answer it came in: two businesses of one installation have a price and a way
//   to their page each. A business that is not listed any more is named by where it answered from.
// - Under the prices every business that was asked says in words how it answered.
// - A search that is not whole says how many did not answer, and speaks of no room only for those that did.
import 'package:deskilo/core/ui/me_kit/me_entry.dart';
import 'package:deskilo/features/directory/domain/availability_answer.dart';
import 'package:deskilo/features/directory/domain/availability_outcome.dart';
import 'package:deskilo/features/directory/presentation/availability_answers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/ui/me_kit/me_host.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _origin = 'https://demo.example.test';

PublicWorkspace _business(String id, String name) => PublicWorkspace(id, _origin, '', {'name': name});

final _nord = _business('nord', 'Atelier Nord');
final _sud = _business('sud', 'Studio Sud');
final _quai = _business('quai', 'Le Quai');

/// A quoted price for one desk and one day, unless something else is said.
Offer _price(
  int minor, {
  int? fees = 0,
  OfferUnit? unit = OfferUnit.day,
  String? resource = 'desk',
  int? party = 1,
  String? eligibility = 'anyone',
  DateTime? until,
}) => Offer(
  source: _origin,
  terms: OfferTerms(
    currency: 'EUR',
    priceMinor: minor,
    taxTreatment: PublicTaxTreatment.included,
    certainty: OfferCertainty.quoted,
    unit: unit,
    resource: resource,
    partySize: party,
    eligibility: eligibility,
    mandatoryFeesMinor: fees,
    validUntil: until,
  ),
);

/// [business] has room, at these [prices].
HostResult _hasRoom(PublicWorkspace business, List<Offer> prices) => HostResult(
  source: _origin,
  workspaceId: business.id,
  outcome: HostOutcome.available,
  answer: AvailabilityAnswer(status: AvailabilityStatus.available, offers: prices),
);

HostResult _said(PublicWorkspace business, HostOutcome outcome) =>
    HostResult(source: _origin, workspaceId: business.id, outcome: outcome);

Future<void> _show(
  WidgetTester tester,
  List<HostResult> answers, {
  List<PublicWorkspace>? listed,
  bool incomplete = false,
  ValueChanged<PublicWorkspace>? onOpen,
  Size size = const Size(390, 1600),
  double? textScale,
}) => pumpApp(
  tester,
  Theme(
    data: meTheme(),
    child: meList([
      AvailabilityAnswers(
        hosts: listed ?? [_nord, _sud, _quai],
        result: AvailabilitySearchResult(hosts: answers, incomplete: incomplete),
        onOpen: onOpen ?? (_) {},
      ),
    ]),
  ),
  overrides: standardTestOverrides(),
  size: size,
  textScale: textScale,
);

/// The entry of [price], and how [business] answered.
Finder _entry(Offer price) => find.byKey(ObjectKey(price));
Finder _answer(PublicWorkspace business) => find.byKey(ValueKey('availability-host-${business.id}'));

Finder _in(Finder entry, String words) => find.descendant(of: entry, matching: find.text(words));

double _top(WidgetTester tester, Finder finder) => tester.getTopLeft(finder).dy;

void main() {
  testWidgets('the least to pay stands first, what comes on top counted in, and is named the cheapest', (tester) async {
    final quai = _price(2000, fees: 1000), sud = _price(2800), nord = _price(2500);
    await _show(tester, [
      _hasRoom(_quai, [quai]),
      _hasRoom(_sud, [sud]),
      _hasRoom(_nord, [nord]),
    ]);
    expect(_in(_entry(nord), '€25.00'), findsOneWidget);
    expect(_in(_entry(sud), '€28.00'), findsOneWidget);
    expect(_in(_entry(quai), '€30.00'), findsOneWidget, reason: '20 and the 10 that have to be paid on top');
    expect(_top(tester, _entry(nord)), lessThan(_top(tester, _entry(sud))));
    expect(_top(tester, _entry(sud)), lessThan(_top(tester, _entry(quai))));
    expect(find.text('Cheapest'), findsOneWidget);
    expect(_in(_entry(nord), 'Cheapest'), findsOneWidget);
  });

  testWidgets('a price that cannot be compared stands after them, says why, and is never the cheapest', (tester) async {
    final known = _price(2500);
    final unsaid = {
      'not compared: no unit stated': _price(100, unit: null),
      'not compared: no duration stated': _price(100, unit: OfferUnit.session),
      'not compared: no resource stated': _price(100, resource: null),
      'not compared: no party size stated': _price(100, party: null),
      'not compared: who may take it is not stated': _price(100, eligibility: null),
      'not compared: fees not stated': _price(100, fees: null),
      'not compared: the quote expired': _price(100, until: kTestNow),
    };
    await _show(tester, [
      _hasRoom(_quai, [...unsaid.values]),
      _hasRoom(_nord, [known]),
    ]);
    for (final MapEntry(key: why, value: price) in unsaid.entries) {
      expect(_in(_entry(price), why), findsOneWidget, reason: why);
      expect(_in(_entry(price), '€1.00'), findsOneWidget, reason: why);
      expect(_top(tester, _entry(price)), greaterThan(_top(tester, _entry(known))), reason: why);
    }
    expect(find.text('Cheapest'), findsOneWidget);
    expect(_in(_entry(known), 'Cheapest'), findsOneWidget);
  });

  testWidgets('two businesses of one installation have a price and a way to their page each', (tester) async {
    final nord = _price(2500), sud = _price(2800), opened = <String>[];
    await _show(
      tester,
      [
        _hasRoom(_nord, [nord]),
        _hasRoom(_sud, [sud]),
      ],
      onOpen: (business) => opened.add(business.id),
    );
    expect(_in(_entry(nord), 'Atelier Nord'), findsOneWidget);
    expect(_in(_entry(sud), 'Studio Sud'), findsOneWidget);
    await tester.tap(_in(_entry(sud), 'Open'));
    await tester.tap(_in(_entry(nord), 'Open'));
    expect(opened, ['sud', 'nord']);
  });

  testWidgets('a business that is not listed any more is named by where it answered from, and has no page to open', (
    tester,
  ) async {
    final price = _price(2500);
    await _show(
      tester,
      [
        _hasRoom(_nord, [price]),
      ],
      listed: const [],
    );
    expect(_in(_entry(price), _origin), findsOneWidget);
    expect(_in(_entry(price), '€25.00'), findsOneWidget);
    expect(_in(_answer(_nord), _origin), findsOneWidget);
    expect(find.text('Open'), findsNothing);
  });

  testWidgets('under the prices every business says in words how it answered', (tester) async {
    final price = _price(2500);
    const words = {
      HostOutcome.available: 'Available',
      HostOutcome.indicative: 'Available, list price',
      HostOutcome.expired: 'Answer expired: search again',
      HostOutcome.unsupported: 'Does not answer this search',
      HostOutcome.unreachable: 'Did not answer',
      HostOutcome.unavailable: 'No room for these dates',
    };
    final asked = {
      for (final outcome in HostOutcome.values) outcome: _business(outcome.name, 'Atelier ${outcome.name}'),
    };
    await _show(
      tester,
      [
        for (final MapEntry(key: outcome, value: business) in asked.entries)
          if (outcome == HostOutcome.available) _hasRoom(business, [price]) else _said(business, outcome),
      ],
      listed: [...asked.values],
      incomplete: true,
    );
    final heading = _top(tester, find.text('What each business answered'));
    expect(_top(tester, _entry(price)), lessThan(heading));
    for (final MapEntry(key: outcome, value: business) in asked.entries) {
      expect(_in(_answer(business), business.name), findsOneWidget, reason: outcome.name);
      expect(_in(_answer(business), words[outcome]!), findsOneWidget, reason: outcome.name);
      expect(_top(tester, _answer(business)), greaterThan(heading), reason: outcome.name);
      expect(
        tester.widget<MeEntry>(_answer(business)).standing.stands,
        const {HostOutcome.available, HostOutcome.indicative}.contains(outcome),
        reason: 'only what has room wears the colour of its business: ${outcome.name}',
      );
    }
  });

  testWidgets('a search that is not whole says how many did not answer, and speaks of no room only for the others', (
    tester,
  ) async {
    const noRoom = 'None of the businesses that answered has room for these dates.';
    await _show(tester, [
      _said(_nord, HostOutcome.unreachable),
      _said(_sud, HostOutcome.unreachable),
      _said(_quai, HostOutcome.unavailable),
    ], incomplete: true);
    expect(find.text('2 businesses did not answer: this search is incomplete.'), findsOneWidget);
    expect(find.text(noRoom), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _show(tester, [
      _hasRoom(_nord, [_price(2500)]),
      _said(_sud, HostOutcome.unreachable),
    ], incomplete: true);
    expect(find.text('1 business did not answer: this search is incomplete.'), findsOneWidget);
    expect(find.text(noRoom), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
    await _show(tester, [_said(_nord, HostOutcome.unavailable)]);
    expect(find.byKey(const ValueKey('availability-incomplete')), findsNothing, reason: 'every business was heard');
    expect(find.text(noRoom), findsOneWidget);
  });

  testWidgets('at 320 with letters twice as large everything has its room', (tester) async {
    await _show(
      tester,
      [
        _hasRoom(_nord, [_price(2500)]),
        _hasRoom(_sud, [_price(100, eligibility: null)]),
        _said(_quai, HostOutcome.unreachable),
      ],
      incomplete: true,
      size: const Size(320, 2400),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
  });
}
