// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the Demo's summary of every business its persona runs, as my_businesses_summary_v1 answers it: today's
// bookings of each business on the Demo's day, what is owed to it from that business's own overview figure (the one
// the organisation overview shows, so the two never differ), in its own currency, and why figures are withheld.
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/workspace/domain/businesses_summary.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';

import '../text/collation.dart';
import 'data/demo_overview_kpi_repository.dart';
import 'demo_fixture.dart';
import 'demo_spaces.dart';

/// The businesses the persona of [fixture] runs, by name.
class DemoBusinessesSummary implements BusinessesSummaryPort {
  DemoBusinessesSummary(this._fixture);

  final DemoFixture _fixture;

  @override
  Future<List<BusinessSummary>> read() async {
    final workspaces = _fixture.workspaces.workspaces;
    final members = await _fixture.workspaces.fetchMyMembers();
    final day = DateTime(_fixture.seededAt.year, _fixture.seededAt.month, _fixture.seededAt.day);
    final month = '${day.year}-${day.month.toString().padLeft(2, '0')}';
    final rows = <BusinessSummary>[];
    for (final member in members) {
      final workspace = workspaces.where((w) => w.id == member.workspaceId).firstOrNull;
      if (workspace == null || businessesRunBy([member], [workspace]) == 0) continue;
      final space = _fixture.space(DemoSpaceKey.of(workspace.id));
      final bookings = (await space.reservations.fetchWindow(
        workspace.id,
        from: day,
        to: day.add(const Duration(days: 1)),
      )).where((r) => r.status != ReservationStatus.cancelled && !r.startsAt.isBefore(day)).length;
      final rights = effectivePermissions(member, workspace);
      final features = effectiveFeatures(resolveEnabledFeatures(workspace.featureFlags));
      final base = (id: workspace.id, name: workspace.name, currency: workspace.currencyCode.toUpperCase());
      if (!rights.contains(WorkspacePermission.viewFinances) || !rights.contains(WorkspacePermission.viewAnalytics)) {
        rows.add(_row(base, bookings, withheld: SummaryWithheld.notPermitted));
        continue;
      }
      if (!features.contains(WorkspaceFeature.workspaceOverview)) {
        rows.add(_row(base, bookings, withheld: SummaryWithheld.notEnabled));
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
      final unpaid = kpi.unpaidCount(workspace.id, day);
      rows.add(
        BusinessSummary(
          workspaceId: base.id,
          name: base.name,
          currency: base.currency,
          bookingsToday: bookings,
          unpaidCount: unpaid,
          overdueCount: overdue.count,
          overdueMinor: overdue.value,
        ),
      );
    }
    return rows..sort((a, b) => compareNames(a.name, b.name));
  }

  static BusinessSummary _row(
    ({String id, String name, String currency}) b,
    int bookings, {
    required SummaryWithheld withheld,
  }) => BusinessSummary(
    workspaceId: b.id,
    name: b.name,
    currency: b.currency,
    bookingsToday: bookings,
    withheld: withheld,
  );
}
