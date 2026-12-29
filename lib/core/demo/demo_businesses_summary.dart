// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the Demo's summary of every business its persona runs, as my_businesses_summary_v1 answers it: today's
// bookings of each business on the Demo's day, what is owed to it from that business's own overview figure (the one
// the organisation overview shows, so the two never differ), in its own currency, and why figures are withheld. Beside
// it, what waits for the persona in each business, as Me lists it.
import 'package:deskilo/features/money/domain/remote_link.dart' show RemoteSide;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/businesses_summary_providers.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart' show visibleForTesting;

import '../storage/start_page_store.dart';
import '../text/collation.dart';
import 'data/demo_overview_kpi_repository.dart';
import 'data/fake_counterparts.dart' show Counterpart;
import 'dataset/demo_dataset_domain.dart' show Member, MemberStatus, eventsAwaitingDecisionBy, mayDecideAlone;
import 'demo_fixture.dart';
import 'demo_spaces.dart';
import 'routing/demo_routing_features.dart'
    show BusinessWaiting, MyWaitingPort, OtherServersPart, OtherServersSide, OtherServersWaiting, myWaitingPortProvider;
import 'seed/demo_counterpart_seed.dart' show demoCounterparts;
import 'seed/demo_remote_link_seed.dart' show demoRemoteLinks;
import 'seed/demo_remote_order_seed.dart' show demoRemoteOrders;

/// The Demo's summary in place of the server's.
List<Override> demoBusinessesSummaryOverrides(DemoFixture fixture) => [
  businessesSummaryPortProvider.overrideWith((ref) => DemoBusinessesSummary(fixture)),
  startPageStoreProvider.overrideWithValue(InMemoryStartPageStore()),
  myWaitingPortProvider.overrideWithValue(DemoMyWaiting(fixture)),
];

/// What waits for the persona of [_fixture] in each of their businesses: the requests that business's own inbox asks
/// them to decide, so that Open shows as many as Me said, and what a linked business sent and was not answered.
@visibleForTesting
class DemoMyWaiting implements MyWaitingPort {
  DemoMyWaiting(this._fixture);

  final DemoFixture _fixture;

  @override
  Future<List<BusinessWaiting>> read() async => [
    for (final member in await _fixture.workspaces.fetchMyMembers())
      if (member.status == MemberStatus.active) await _of(member),
  ];

  /// What waits in the one business [member] belongs to, with the time of the oldest.
  Future<BusinessWaiting> _of(Member member) async {
    final id = member.workspaceId;
    final events = _fixture.space(DemoSpaceKey.of(id)).events;
    final all = await events.fetchEvents(id);
    final waiting = eventsAwaitingDecisionBy(
      member,
      all,
      policies: await events.fetchValidationPolicies(id),
      decisions: await events.fetchDecisions(id, [for (final e in all) e.id]),
      alone: mayDecideAlone(member, all) ? (await events.fetchDecisionOverview(id)).alone : const {},
    );
    final orders = [
      for (final c in await demoCounterparts(_fixture).of(id) ?? const <Counterpart>[])
        // what was proposed, or a change of an order both have; one the seller took into its draft was answered
        if (c.sync?.toAnswer case final ask? when ask.agreedAt == null) ask.madeAt else if (c.canAnswer) c.proposedAt,
    ];
    final rest = [for (final e in waiting) e.createdAt, ...orders]..sort();
    final servers = await _otherServers(member);
    final times = [...rest, for (final part in servers) ?part.since]..sort();
    return BusinessWaiting(
      workspaceId: id,
      count: servers.fold(waiting.length + orders.length, (sum, part) => sum + part.count),
      since: times.firstOrNull,
      otherServers: servers,
      restSince: rest.firstOrNull,
    );
  }

  /// What the business of [member] has to do for those on other servers, by the parts the server names; for whoever runs it.
  Future<List<OtherServersWaiting>> _otherServers(Member member) async {
    final id = member.workspaceId;
    final workspace = _fixture.workspaces.workspaces.where((w) => w.id == id).firstOrNull;
    if (workspace == null || businessesRunBy([member], [workspace]) == 0) return const [];
    final on = effectiveFeatures(resolveEnabledFeatures(workspace.featureFlags), country: workspace.countryCode);
    if (!on.contains(WorkspaceFeature.businessesOnOtherServers)) return const [];
    DateTime now() => _fixture.seededAt;
    final links = await demoRemoteLinks(_fixture, now).of(id);
    final orders = await demoRemoteOrders(_fixture).of(id);
    return [
      ?_part(OtherServersPart.agree, [
        for (final l in links.waiting)
          if (l.waitsForUs && links.mayAgree || links.asksForInvitation(l)) (side: l.side, record: l.partyId, since: null),
      ]),
      ?_part(OtherServersPart.messages, [
        for (final l in links.waiting)
          if (l.attention != null && l.movedTo == null)
            (side: l.side, record: l.partyId, since: l.attentionAt)
          else if (links.asksWhereItIs(l))
            (side: l.side, record: l.partyId, since: l.movedSaidAt),
      ]),
      ?_part(OtherServersPart.orders, [
        for (final o in orders)
          if (o.waitsForUs) (side: o.side, record: o.documentId, since: o.since),
      ]),
    ];
  }

  /// One [part] with [waits]: its side and its record where there is only one; null when nothing waits.
  static OtherServersWaiting? _part(OtherServersPart part, List<({RemoteSide side, String? record, DateTime? since})> waits) {
    if (waits.isEmpty) return null;
    final sides = {for (final w in waits) w.side}, records = {for (final w in waits) w.record};
    return OtherServersWaiting(
      part: part,
      count: waits.length,
      since: ([for (final w in waits) ?w.since]..sort()).firstOrNull,
      side: sides.length == 1 ? OtherServersSide.values.byName(sides.single.name) : null,
      record: records.length == 1 ? records.single : null,
    );
  }
}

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
