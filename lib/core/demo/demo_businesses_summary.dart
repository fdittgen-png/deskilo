// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the Demo's summary of every business its persona runs, as my_businesses_summary_v1 answers it: today's
// bookings of each business on the Demo's day, what is owed to it from that business's own overview figure (the one
// the organisation overview shows, so the two never differ), in its own currency, and why figures are withheld.
import 'package:deskilo/features/workspace/providers/businesses_summary_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart' show visibleForTesting;

import '../storage/start_page_store.dart';
import '../text/collation.dart';
import 'data/demo_overview_kpi_repository.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';

/// The Demo's summary in place of the server's.
List<Override> demoBusinessesSummaryOverrides(DemoFixture fixture) => [
  businessesSummaryPortProvider.overrideWith((ref) => DemoBusinessesSummary(fixture)),
  startPageStoreProvider.overrideWithValue(InMemoryStartPageStore()),
];

/// The businesses the persona of [fixture] runs, by name.
@visibleForTesting
class DemoBusinessesSummary implements BusinessesSummaryPort {
  DemoBusinessesSummary(this._fixture);

  final DemoFixture _fixture;

  @override
  Future<List<BusinessSummary>> read() async {
    final workspaces = _fixture.workspaces.workspaces;
    final members = await _fixture.workspaces.fetchMyMembers();
    final day = DateTime(_fixture.seededAt.year, _fixture.seededAt.month, _fixture.seededAt.day);
    final month = yearMonth(day.year, day.month);
    final rows = <BusinessSummary>[];
    for (final member in members) {
      final workspace = workspaces.where((w) => w.id == member.workspaceId).firstOrNull;
      if (workspace == null || businessesRunBy([member], [workspace]) == 0) continue;
      final space = _fixture.space(DemoSpaceKey.of(workspace.id));
      final window = await space.reservations.fetchWindow(
        workspace.id,
        from: day,
        to: DateTime(day.year, day.month, day.day + 1),
      );
      final bookings = window.where((r) => r.held && !r.startsAt.isBefore(day)).length;
      final row = BusinessSummary(
        workspaceId: workspace.id,
        name: workspace.name,
        currency: workspace.currencyCode.toUpperCase(),
        bookingsToday: bookings,
        withheld: summaryWithheldFor(member, workspace),
      );
      if (!row.hasFigures) {
        rows.add(row);
        continue;
      }
      final kpi = DemoOverviewKpiRepository(
        workspaces: space.workspaces,
        events: space.events,
        money: space.money,
        now: _fixture.seededAt,
        timezoneOf: (_) => workspace.timezone,
      );
      final overdue = await kpi.figure(workspace.id, 'sales.overdue_receivables', fromMonth: month, toMonth: month);
      rows.add(
        BusinessSummary(
          workspaceId: row.workspaceId,
          name: row.name,
          currency: row.currency,
          bookingsToday: bookings,
          unpaidCount: kpi.unpaidCount(workspace.id, day),
          overdueCount: overdue.count,
          overdueMinor: overdue.value,
        ),
      );
    }
    return rows..sort((a, b) => compareNames(a.name, b.name));
  }
}
