// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: a visit is taken up again from what its tab kept, until the server's end of it; anything else in the tab is no visit.
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/data/look_visit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'look_samples.dart';

void main() {
  final now = DateTime.utc(2027, 7, 1, 12);

  test('the offer says each text in the language asked for, else in English', () {
    final scenario = sampleScenario();
    expect(scenario.name.of('de'), 'Das Tal');
    expect(scenario.about.of('de'), 'Two businesses by a river.');
    expect(scenario.businesses.last.sights.keys, [LookSight.owner]);
    expect(LookOffer.fromJson(sampleOffer(searched: true)).inSearchEngines, isTrue);
    expect(LookOffer.fromJson(const {'scenarios': <Object?>[]}).scenarios, isEmpty);
  });

  test('a visit goes on at another business, with the sight that business has', () {
    final scenario = sampleScenario();
    final member = sampleVisit(sight: LookSight.member);
    expect(member.at(scenario.businesses.last).sight, LookSight.owner, reason: 'Forge lends only its owner');
    expect(member.at(scenario.businesses.first).sight, LookSight.member);
  });

  test('a visit outlives a reload of the tab until its time is over', () {
    final kept = sampleVisit(sight: LookSight.member, endsAt: now.add(const Duration(minutes: 1))).toTab();
    final back = LookVisit.fromTab(kept, now);
    expect(back?.header, '$sampleMill/member/visit-1');
    expect(back?.scenario.businesses, hasLength(2));
    expect(back?.ended, isNull);
  });

  test('a visit that ended stays in the tab as one that ended: its address must not open the same page of somebody\'s own business', () {
    final short = sampleVisit(sight: LookSight.member, endsAt: now.add(const Duration(minutes: 1)));
    final slept = LookVisit.fromTab(short.toTab(), now.add(const Duration(minutes: 2)));
    expect((slept?.ended, slept?.sight, slept?.fromReload), (LookEnd.over, LookSight.member, true));
    final closed = LookVisit.fromTab(short.endedBy(LookEnd.closed).toTab(), now);
    expect(closed?.ended, LookEnd.closed, reason: 'the business was taken away, and no other visit is offered');
  });

  test('where it was begun is kept over a reload, by another business, by other eyes and by its end', () {
    final here = LookVisit(
      id: 'visit-1',
      endsAt: DateTime.utc(2099),
      scenario: sampleScenario(),
      business: sampleScenario().businesses.first,
      sight: LookSight.owner,
      from: LookFrom.places,
    );
    final all = [LookVisit.fromTab(here.toTab(), now), here.at(here.scenario.businesses.last), here.endedBy(LookEnd.over)];
    expect([for (final visit in all) visit?.from], everyElement(LookFrom.places));
    expect(LookFrom.of('elsewhere'), LookFrom.page);
  });

  test('what is no visit opens none', () {
    for (final text in [null, '', 'x', '[]', '{}', '{"visit":"a","ends_at":"2099-01-01T00:00:00Z"}']) {
      expect(LookVisit.fromTab(text, now), isNull, reason: '$text');
    }
  });
}
