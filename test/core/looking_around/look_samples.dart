// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two made-up businesses as the server answers them, for the tests of a visit.
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/data/look_visit.dart';
import 'package:deskilo/core/looking_around/look_providers.dart';

const sampleMill = '00000000-0000-4000-8000-0000000000a1';
const sampleForge = '00000000-0000-4000-8000-0000000000a2';
const sampleOwner = '00000000-0000-4000-8000-0000000000b1';
const sampleMember = '00000000-0000-4000-8000-0000000000b2';
const sampleForgeOwner = '00000000-0000-4000-8000-0000000000b3';

/// The answer of `look_scenarios_v1`; Forge lends only its owner's sight.
Map<String, Object?> sampleOffer({bool searched = false}) => {
  'in_search_engines': searched,
  'visit_minutes': 30,
  'scenarios': [
    {
      'key': 'valley',
      'name': {'en': 'The valley', 'de': 'Das Tal'},
      'about': {'en': 'Two businesses by a river.'},
      'country': 'CH',
      'currency': 'CHF',
      'language': 'de',
      'time_zone': 'Europe/Zurich',
      'first_day': '2027-01-01',
      'last_day': '2027-06-30',
      'businesses': [
        {
          'id': sampleMill,
          'name': 'Mill',
          'about': {'en': 'Flour and bread.', 'de': 'Mehl und Brot.'},
          'sights': {'owner': sampleOwner, 'member': sampleMember},
          'today': '2027-06-30',
        },
        {
          'id': sampleForge,
          'name': 'Forge',
          'about': {'en': 'Gates and knives.'},
          'sights': {'owner': sampleForgeOwner},
          'today': '2027-06-30',
        },
      ],
    },
  ],
};

LookScenario sampleScenario() => LookOffer.fromJson(sampleOffer()).scenarios.single;

/// A visit that ends long after any test does.
LookVisit sampleVisit({LookSight sight = LookSight.owner, DateTime? endsAt}) => LookVisit(
  id: 'visit-1',
  endsAt: endsAt ?? DateTime.utc(2099),
  scenario: sampleScenario(),
  business: sampleScenario().businesses.first,
  sight: sight,
);

/// An app in which [sampleVisit] goes on.
class SampleVisitGoesOn extends LookVisits {
  @override
  LookVisit? build() => sampleVisit();
}
