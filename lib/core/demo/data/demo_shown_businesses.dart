// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The examples the operator of the Demo's server shows to visitors: one village with three businesses, one of each kind the page
// tells apart.
import '../../../features/workspace/domain/shown_business.dart';

/// Whose eyes visitors of the Demo's examples look with.
const demoExampleOwner = 'Mette Holm';

/// The Demo's examples on [today].
ShownBusinesses demoShownBusinesses(DateTime today) {
  const village = LookScenario(
    key: 'village-by-the-fjord',
    names: {
      'en': 'A village by the fjord',
      'de': 'Ein Dorf am Fjord',
      'fr': 'Un village au bord du fjord',
      'es': 'Un pueblo junto al fiordo',
      'it': 'Un villaggio sul fiordo',
    },
    country: 'DK',
    firstDay: '2026-01-01',
    lastDay: '2026-06-30',
    businesses: ['Smedjen', 'Kroen', 'Møllen'],
  );
  String dayBefore(int days) => today.subtract(Duration(days: days)).toIso8601String().split('T').first;
  return ShownBusinesses(
    scenarios: const [village],
    shown: [
      ShownBusiness(
        id: '7a1c4e90-3d52-4b8f-a6e1-08c5d2f79b34',
        name: 'Smedjen',
        scenario: village.key,
        since: today.subtract(const Duration(days: 12)),
        open: true,
        owner: demoExampleOwner,
        member: 'Jonas Lund',
      ),
      ShownBusiness(
        id: 'c25f0b6d-91e7-4f3a-8d04-5b7e6a1c92f8',
        name: 'Kroen',
        scenario: village.key,
        since: today.subtract(const Duration(days: 2)),
        open: false,
        owner: 'Karen Dahl',
        waitsFor: const ['Møllen'],
      ),
    ],
    couldBe: [
      ShownBusinesses.showable('e8b36d17-6c04-4a95-b2f0-4d9a7c31e560', 'Møllen', const [village]),
    ],
    days: [
      (day: dayBefore(1), visitors: 14, visits: 17),
      (day: dayBefore(2), visitors: 1, visits: 1),
    ],
  );
}
