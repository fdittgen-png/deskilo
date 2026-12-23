// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the Demo's owner runs the reference organisation's businesses: the summary lists each with its own
// currency, and Milan's overdue figure is the one its overview shows.
import 'package:deskilo/core/demo/demo_businesses_summary.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_organisation_overview.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_organisation_seed.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the owner sees every business they run; Milan owes what its overview says', () async {
    final fixture = DemoFixture.build();
    final rows = await DemoBusinessesSummary(fixture).read();
    expect(rows.length, greaterThanOrEqualTo(2));
    final milan = rows.firstWhere((r) => r.workspaceId == demoMilanSpaceId);
    expect(milan.currency, 'EUR');
    expect(rows.firstWhere((r) => r.workspaceId == demoZurichSpaceId).currency, 'CHF');
    final day = fixture.seededAt;
    final month = '${day.year}-${day.month.toString().padLeft(2, '0')}';
    final organisation = (await demoOrganisations(fixture.workspaces)).first;
    final overview = await demoOrganisationOverview(fixture, organisation.id, month);
    final house = overview.houses.firstWhere((h) => h.workspaceId == demoMilanSpaceId);
    expect(milan.overdueMinor, house.overdue?.minor, reason: 'one figure, read the same way');
    expect(milan.overdueCount, greaterThan(0), reason: 'Milan has an invoice overdue');
  });

  test('something waits for the owner in two businesses or more, each with its time', () async {
    final rows = await DemoMyWaiting(DemoFixture.build()).read();
    final waiting = [for (final r in rows) if (r.count > 0) r];
    expect(waiting.length, greaterThanOrEqualTo(2), reason: '${[for (final r in rows) (r.workspaceId, r.count)]}');
    expect(waiting.every((r) => r.since != null && !r.partial), isTrue);
  });
}
