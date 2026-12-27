// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the sites in the Demo: with what is not placed they are the figures the Demo shows for the business.
import 'package:deskilo/core/demo/data/sales_kpi_repository.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_sessions.dart';
import 'package:deskilo/features/workspace/domain/site_figures.dart';
import 'package:deskilo/features/workspace/providers/cost_allocation_providers.dart';
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/sales_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/site_figures_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final id in ['ws-1']) {
    test('$id: each figure of the sites adds up to the figure of the business', () async {
      final fixture = DemoFixture.build();
      final container = ProviderContainer(overrides: demoOverrides(fixture));
      addTearDown(container.dispose);
      container
        ..listen(myPermissionsProvider, (_, _) {})
        ..listen(enabledFeaturesSyncProvider, (_, _) {});
      await pumpEventQueue();
      await container.read(activeWorkspaceIdProvider.notifier).select(id);
      await pumpEventQueue();
      await container.read(myMemberProvider.future);
      await container.read(enabledFeaturesProvider.future);
      final space = fixture.workspaces.workspaces.firstWhere((w) => w.id == id);
      final zone = workspaceLocationOf(space.timezone);
      final day = tz.TZDateTime.from(fixture.seededAt, zone);
      for (final period in [
        BiPeriod.containing(BiGrain.month, day).shift(-1),
        BiPeriod.containing(BiGrain.quarter, day).shift(-1),
        BiPeriod.containing(BiGrain.year, day),
      ]) {
        final read = await container.read(siteFiguresRepositoryProvider).read(id, period);
        final months = monthsOf(period);
        final from = tz.TZDateTime(zone, period.year, period.startMonth);
        final to = tz.TZDateTime(zone, period.year, period.startMonth + period.grain.months);
        num total(SiteFigure figure) => read.figures[figure]!.parts.single.total;
        for (final MapEntry(key: figure, value: f) in read.figures.entries) {
          for (final p in f.parts) {
            expect(p.sites.values.fold<num>(p.notPlaced, (s, v) => s + v), p.total, reason: '$figure $period');
          }
        }

        final sales = await container
            .read(salesKpiRepositoryProvider)
            .quality(id, fromMonth: months.from, toMonth: months.to);
        expect(
          total(SiteFigure.bookings),
          [
            for (final k in sales.kinds)
              if (DemoSalesKpiRepository.bookingKinds.contains(k.kind)) k.netMinor!,
          ].fold(0, (s, v) => s + v),
        );
        final costs = await container
            .read(costAllocationRepositoryProvider)
            .summary(id, fromMonth: months.from, toMonth: months.to);
        expect(total(SiteFigure.costs), costs.operatingCostsMinor);
        final seats = await container.read(kpiRepositoryProvider).seatCapacity(id, from: from, to: to);
        expect(total(SiteFigure.hours), (seats.reservedSeatHours * 3600).round());
        final classes = await container
            .read(sessionSalesReaderProvider)!(id, from: from, to: to, query: const SessionKpiQuery());
        expect(total(SiteFigure.classes), classes.currencies.fold<int>(0, (s, c) => s + c.whole.value));
        final goods = await container.read(stockTraceReaderProvider).valuation(id);
        expect(total(SiteFigure.goods), goods.knownTotalMinor);
        final stock = read.figures[SiteFigure.goods]!.parts.single;
        expect(stock.sites.keys, unorderedEquals(['demo-site-studio', 'demo-site-garage']), reason: 'both sites have goods');
        expect(stock.notPlaced, greaterThan(0), reason: 'the main store says of no site that it stands there');
      }
    });
  }

  test('every business is answered with its own sites, the same ones the menu counts', () async {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
    addTearDown(container.dispose);
    container
      ..listen(myPermissionsProvider, (_, _) {})
      ..listen(enabledFeaturesSyncProvider, (_, _) {});
    for (final id in ['ws-1', 'ws-3', 'ws-4', 'ws-5', 'ws-6']) {
      await container.read(activeWorkspaceIdProvider.notifier).select(id);
      await pumpEventQueue();
      final read = await container
          .read(siteFiguresRepositoryProvider)
          .read(id, const BiPeriod(BiGrain.year, 2026, 1));
      final sites = await container.read(sitesProvider.future);
      expect(sites, isNotEmpty, reason: id);
      expect(read.sites.map((s) => s.name), sites.map((s) => s.name), reason: id);
    }
  });

  test('somebody with no figure is refused, and a figure whose function is off is absent', () async {
    final fixture = DemoFixture.build();
    final container = ProviderContainer(
      overrides: [
        ...demoOverrides(fixture),
        siteFiguresOpenProvider.overrideWithValue(const {SiteFigure.hours}),
      ],
    );
    addTearDown(container.dispose);
    const month = BiPeriod(BiGrain.month, 2026, 4);
    final read = await container.read(siteFiguresRepositoryProvider).read('ws-1', month);
    expect(read.figures.keys, [SiteFigure.hours]);
    final none = ProviderContainer(
      overrides: [...demoOverrides(fixture), siteFiguresOpenProvider.overrideWithValue(const {})],
    );
    addTearDown(none.dispose);
    await expectLater(
      none.read(siteFiguresRepositoryProvider).read('ws-1', month),
      throwsA(isA<KpiForbidden>()),
    );
  });
}
