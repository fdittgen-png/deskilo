// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3785 — the analyses the Demo used to answer "no server in this mode":
// the cost figures, the cost allocation and the overview's own figures,
// each computed from the space being looked at, with its own stores, in
// its own currency. #3797 — each space's own purchases, register and lease
// (Leipzig's are empty), and each space's month and day read on the Demo's
// clock in the space's own time zone, as the server reads them.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/money/providers/asset_valuation_providers.dart';
import '../../features/money/providers/premises_lease_providers.dart';
import '../../features/workspace/domain/workspace.dart';
import '../../features/workspace/providers/cost_allocation_providers.dart';
import '../../features/workspace/providers/kpi_providers.dart';
import '../../features/workspace/providers/overview_kpi_providers.dart';
import '../../features/workspace/providers/session_rows_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../time/workspace_calendar.dart' show workspaceLocationOf;
import 'data/asset_valuation_repository.dart';
import 'data/demo_class_week.dart' show demoClassesOf;
import 'data/demo_cost_allocation_repository.dart';
import 'data/demo_cost_kpi_repository.dart';
import 'data/demo_money.dart' show DemoMoney;
import 'data/demo_overview_kpi_repository.dart';
import 'data/demo_session_analysis.dart';
import 'data/demo_session_clients.dart' show DemoBookableCustomers;
import 'data/demo_session_fees.dart' show demoClassFeesOf;
import 'data/demo_session_kpi.dart';
import 'data/demo_session_sales.dart';
import 'data/demo_sessions.dart' show demoCountedClassesOf, demoSightOf;
import 'data/demo_site_figures.dart';
import 'data/kpi_repositories.dart' show DemoCapacityKpiRepository;
import 'data/lease_commitment_repository.dart';
import 'data/premises_lease_repository.dart';
import 'data/purchase_repository.dart';
import 'data/room_rental_repository.dart';
import 'data/workspace_asset_repository.dart';
import 'demo_city_commerce_overrides.dart'
    show demoOpenPayables, demoOpenQuotes, demoOpenReceivables, demoSalesFiguresOf;
import 'demo_fixture.dart';
import 'demo_space_pick.dart';
import 'demo_space_rentals.dart' show demoRentalCharges;
import 'demo_space_stores.dart';
import 'routing/demo_space_stock_ports.dart' show demoGoodsToReorder, demoStockSeeded, demoStockWorthOf;
import 'routing/demo_space_till_ports.dart' show demoCounterSales;
import 'seed/demo_course_features.dart'
    show deskCustomersPortProvider, sessionAnalysisPortProvider, sessionBookingPortProvider;
import 'seed/demo_purchase_seed.dart';

/// A field of the space's workspace record, by its id.
String Function(String) _recordOf(
  DemoFixture fixture,
  String Function(Workspace workspace) field,
) =>
    (id) => switch (fixture.workspaces.workspaces
        .where((w) => w.id == id)
        .firstOrNull) {
      final w? => field(w),
      null => '',
    };

/// #3846 — the cost-allocation rules of the space [key], one store kept for
/// the session (on the space's stores, so a switch of persona keeps them).
DemoCostAllocationRepository demoCostAllocation(
  DemoFixture fixture,
  DemoSpaceKey key,
  FakePurchaseRepository purchases,
) => DemoCostAllocationRepository(
  purchases: purchases,
  plan: fixture.space(key).floorPlan,
  currencyOf: _recordOf(fixture, (w) => w.currencyCode),
  timezoneOf: _recordOf(fixture, (w) => w.timezone),
  siteNameOf: (id) =>
      fixture.workspaces.sites.where((s) => s.id == id).firstOrNull?.name ??
      '',
  defaultSiteId: fixture.workspaces.sites.where((s) => s.workspaceId == key.id && s.isDefault).firstOrNull?.id,
  rentBillsOf: (workspaceId, leaseId) => _rentBills(fixture.stores.at(key), workspaceId, leaseId),
  now: fixture.seededAt,
);

/// The bills linked to a period of the rent of the lease [leaseId], without the links that were taken back.
Future<Set<String>> _rentBills(DemoSpaceStores space, String workspaceId, String leaseId) async {
  final rents = await space.figures.contracts.lease.rentTerms(workspaceId, leaseId);
  final page = await space.figures.commitments.fetchCommitments(workspaceId, leaseId);
  return {
    for (final o in page.occurrences)
      if (rents.contains(o.termId))
        for (final m in o.matches)
          if (!m.reversed) m.purchaseId,
  };
}

/// The cost figures and the cost allocation of each space, from [costs],
/// and the overview's own figures.
List<Override> _analysisOverrides(
  DemoFixture fixture,
  DemoSpaces<DemoCostSources> costs,
) {
  final now = fixture.seededAt;
  final currencyOf = _recordOf(fixture, (w) => w.currencyCode);
  final timezoneOf = _recordOf(fixture, (w) => w.timezone);
  return [
    costKpiRepositoryProvider.overrideWith(
      (ref) => DemoCostKpiRepository(
        sources: demoPickSpace(ref, costs),
        currencyOf: currencyOf,
        timezoneOf: timezoneOf,
        features: () => ref.read(enabledFeaturesSyncProvider),
        now: now,
        ready: demoStockSeeded(ref),
      ),
    ),
    costAllocationRepositoryProvider.overrideWith(
      (ref) => fixture.stores.at(demoOpenSpace(ref)).allocation,
    ),
    _overviewOverride(fixture, timezoneOf),
    // how full the classes were, from the rosters the class pages mark
    sessionFiguresReaderProvider.overrideWith((ref) {
      final clock = fixture.spaceMoney.at(demoOpenSpace(ref)).clock;
      final held = demoCountedClassesOf(ref);
      return (workspaceId, {required from, required to, required query}) async => demoSessionsHeld(
        await held(from, to),
        from: from,
        to: to,
        query: query,
        now: clock(),
        timezone: timezoneOf(workspaceId),
      );
    }),
    // what the classes brought in, from the business's own invoices and payments, and the rows behind every figure
    sessionSalesReaderProvider.overrideWith((ref) => _moneyOf(ref, fixture, timezoneOf).sales),
    sessionRowsRepositoryProvider.overrideWith((ref) => _moneyOf(ref, fixture, timezoneOf)),
    _siteFiguresOverride(fixture, timezoneOf),
    // the lists behind the figures on classes, over the same stores as the figures
    sessionAnalysisPortProvider.overrideWith(
      (ref) => _analysisOf(ref, fixture.spaceMoney.at(demoOpenSpace(ref)).clock, timezoneOf),
    ),
  ];
}

/// The figures of the sites side by side of the Demo's open space, over the stores the figures of the business are read from,
/// for whoever looks at that moment.
Override _siteFiguresOverride(
  DemoFixture fixture,
  String Function(String) timezoneOf,
) => demoSiteFiguresOverride((ref) {
  final key = demoOpenSpace(ref);
  final space = fixture.space(key);
  final keepsStock = key == DemoSpaceKey.home || key == DemoSpaceKey.shop;
  final stock = demoStockWorthOf(ref, reads: keepsStock);
  return (
    plan: space.floorPlan,
    sites: () => [
      for (final s in space.workspaces.sitesOf(key.id)) (id: s.id, name: s.name, isDefault: s.isDefault),
    ],
    sales: demoSalesFiguresOf(ref),
    bookings: () => [
      for (final b in fixture.spaceReservations.at(key).reservations)
        (
          memberId: b.memberId,
          startsAt: b.startsAt,
          place: _placeOf({'seat': b.seatId, 'desk': b.deskId, 'office': b.officeId, 'level': b.levelId}),
        ),
    ],
    rentals: demoRentalCharges(fixture, key),
    classes: _moneyOf(ref, fixture, timezoneOf),
    rooms: () async => {
      for (final r in await demoClassesOf(space.money).rooms())
        r.name: r.place == null ? null : (kind: r.place!.kind, id: r.place!.id),
    },
    costs: ref.watch(costAllocationRepositoryProvider) as DemoCostAllocationRepository,
    hours: ref.watch(kpiRepositoryProvider) as DemoCapacityKpiRepository,
    stock: stock.worth,
    stores: () => stock.stands(key.id),
    zone: workspaceLocationOf(timezoneOf(key.id)),
    now: fixture.spaceMoney.at(key).clock,
  );
});

/// The first place of [ids], a place's id by its kind, that is named; null when none is.
DemoPlaceAt? _placeOf(Map<String, String?> ids) =>
    [for (final MapEntry(key: kind, value: id) in ids.entries) if (id != null) (kind: kind, id: id)].firstOrNull;

/// The classes and the money of the Demo's open space, asked with the rights the person has at that moment.
DemoSessionMoney _moneyOf(Ref ref, DemoFixture fixture, String Function(String) timezoneOf) {
  final money = fixture.spaceMoney.at(demoOpenSpace(ref));
  final held = demoCountedClassesOf(ref);
  return DemoSessionMoney(
    classes: () => held(DateTime.utc(1970), DateTime.utc(9999)),
    facts: (classes) => demoSaleFactsOf(money, classes, now: money.clock()),
    mayFinances: () async => (await demoSightOf(ref)).finances,
    mayPeople: () async => (await demoSightOf(ref)).people,
    now: money.clock,
    timezoneOf: timezoneOf,
    fees: () => demoClassFeesOf(ref),
  );
}

/// The overview's own figures of each space, from its members, requests,
/// invoices, classes and passes.
Override _overviewOverride(
  DemoFixture fixture,
  String Function(String) timezoneOf,
) {
  final spaces = demoSpacesOf((key) => fixture.space(key));
  return overviewKpiRepositoryProvider.overrideWith((ref) {
    final space = demoPickSpace(ref, spaces);
    return DemoOverviewKpiRepository(
      workspaces: space.workspaces,
      events: space.events,
      money: space.money,
      now: fixture.seededAt,
      timezoneOf: timezoneOf,
      analysis: _analysisOf(ref, space.money.clock, timezoneOf),
      firstFigures: DemoFirstFigures(
        receivables: (id) => demoOpenReceivables(ref, id),
        payables: (id) => demoOpenPayables(ref, id),
        sales: (id) => demoCounterSales(ref, id),
        openQuotes: (id) => demoOpenQuotes(ref, id),
        toReorder: (id) => demoGoodsToReorder(ref, id),
      ),
    );
  });
}

/// The classes and passes of the Demo's open space, over the stores its class pages and its customers page read.
DemoSessionAnalysis _analysisOf(Ref ref, DateTime Function() now, String Function(String) timezoneOf) =>
    DemoSessionAnalysis(
      booking: ref.watch(sessionBookingPortProvider),
      // the figures of the years count whoever was there, also who has left since
      customers: switch (ref.watch(deskCustomersPortProvider)) {
        final DemoBookableCustomers desk => desk.everybody,
        final desk => desk,
      },
      now: now,
      zoneOf: timezoneOf,
    );

/// One space's equipment register, lease and rented rooms.
typedef DemoSpaceContracts = ({
  FakeWorkspaceAssetRepository assets,
  FakePremisesLeaseRepository lease,
  FakeRoomRentalRepository rooms,
});

/// One space's contracts with the accountant's valuations of its equipment
/// and what its lease and rooms still expect.
typedef DemoSpaceBooks = ({
  DemoSpaceContracts contracts,
  FakeAssetValuationRepository valuations,
  FakeLeaseCommitmentRepository commitments,
});

/// #2576 the accountant's valuations of each space's equipment, #2575 what
/// its lease still expects, and #3785 the analyses the Demo computes: the
/// cost figures from them, the cost allocation, the overview's own figures.
/// The main space's book values come with its monthly closing (#3794), its
/// commitments with the service charge and the studio (#3794).
List<Override> demoBookFigureOverrides(
  DemoFixture fixture,
  DemoSpaces<DemoPurchasing> purchasing,
  DemoSpaces<DemoSpaceBooks> figures,
) {
  final DemoSpaces<DemoSpaceContracts> spaces = demoMapSpaces(figures, (f) => f.contracts);
  final DemoSpaces<FakeAssetValuationRepository> valuations = demoMapSpaces(figures, (f) => f.valuations);
  final DemoSpaces<FakeLeaseCommitmentRepository> commitments = demoMapSpaces(figures, (f) => f.commitments);
  DemoCostSources sources(
    DemoPurchasing p,
    DemoMoney Function() money,
    DemoSpaceContracts c,
    FakeAssetValuationRepository v,
    FakeLeaseCommitmentRepository l,
  ) => (
    purchases: p.purchases,
    invoices: () => money().invoices,
    till: () => money().till(),
    assets: c.assets,
    valuations: v,
    commitments: l,
    leases: c.lease,
    rooms: c.rooms,
  );
  return [
    assetValuationRepositoryProvider.overrideWith(
      (ref) => demoPickSpace(ref, valuations),
    ),
    leaseCommitmentRepositoryProvider.overrideWith(
      (ref) => demoPickSpace(ref, commitments),
    ),
    ..._analysisOverrides(
      fixture,
      demoSpacesOf(
        (key) => sources(
          purchasing.at(key),
          () => fixture.space(key).money,
          spaces.at(key),
          valuations.at(key),
          commitments.at(key),
        ),
      ),
    ),
  ];
}
