// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The model of the figures of the sites against the shape the server answers in, and who may open which figure.
import 'dart:io';

import 'package:deskilo/features/workspace/data/supabase_site_figures.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/site_figures.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fixtures/site_figures_answer.dart';

void main() {
  test('the answer of the server is read whole: two currencies, a deleted site, the notes', () {
    final read = siteFiguresFromJson(siteFiguresAnswer());
    expect((read.fromMonth, read.toMonth, read.notOver), ('2026-06', '2026-07', true));
    expect(read.takenOverOn, DateTime(2026, 7, 4));
    expect(read.sites, [
      (id: 'site-a', name: 'Atelier', gone: false),
      (id: 'site-b', name: 'Garage', gone: false),
      (id: 'site-old', name: 'Quai', gone: true),
    ]);
    final bookings = read.figures[SiteFigure.bookings]!;
    expect(bookings.partly, isTrue);
    expect([for (final p in bookings.parts) (p.currency, p.total, p.notPlaced)], [('EUR', 120050, 2000), ('USD', 30000, 0)]);
    expect(bookings.parts.first.sites, {'site-a': 100000, 'site-old': 18050});
    final hours = read.figures[SiteFigure.hours]!.parts.single;
    expect((hours.currency, hours.total), (null, 5400.5));
    expect(read.figures.keys, isNot(contains(SiteFigure.classes)), reason: 'a figure that is absent stays absent');
    expect(read.isEmpty, isFalse);
    expect(read.hasNotPlaced(SiteFigure.bookings), isTrue);
    expect(read.hasNotPlaced(SiteFigure.hours), isFalse);
  });

  test('in every part the sites and what is not placed are the business', () {
    for (final figure in siteFiguresFromJson(siteFiguresAnswer()).figures.values) {
      for (final part in figure.parts) {
        expect(part.sites.values.fold<num>(part.notPlaced, (sum, v) => sum + v), part.total);
      }
    }
  });

  test('every key the server writes is one the model reads, and every figure has a name here', () {
    final sql = File('supabase/migrations/1462_site_figures.sql').readAsStringSync();
    final answer = sql.substring(sql.lastIndexOf('return jsonb_build_object('));
    for (final key in siteFiguresAnswer().keys) {
      expect(answer, contains("'$key'"));
    }
    for (final figure in SiteFigure.values) {
      expect(sql, contains("'${figure.wire}'"));
    }
  });

  test('the months of a month, a quarter and a year', () {
    expect(monthsOf(const BiPeriod(BiGrain.month, 2026, 2)), (from: '2026-02', to: '2026-02'));
    expect(monthsOf(const BiPeriod(BiGrain.quarter, 2026, 3)), (from: '2026-07', to: '2026-09'));
    expect(monthsOf(const BiPeriod(BiGrain.year, 2026, 1)), (from: '2026-01', to: '2026-12'));
  });

  test('who may open which figure', () {
    const all = WorkspaceFeature.values;
    Set<SiteFigure> open(Set<WorkspacePermission> may, [Set<WorkspaceFeature> off = const {}]) =>
        openSiteFigures(all.toSet().difference(off), may);
    expect(open({}), isEmpty);
    expect(open({WorkspacePermission.manageBilling}), {SiteFigure.rentals});
    expect(open({WorkspacePermission.viewAnalytics}), {SiteFigure.hours});
    expect(open({WorkspacePermission.viewStock}), isEmpty);
    expect(open({WorkspacePermission.viewStock, WorkspacePermission.managePurchases}), {SiteFigure.goods});
    expect(open({WorkspacePermission.viewAnalytics, WorkspacePermission.viewFinances}), {
      SiteFigure.bookings, SiteFigure.classes, SiteFigure.costs, SiteFigure.hours, //
    });
    expect(open({WorkspacePermission.manageBilling}, {WorkspaceFeature.moneyTab}), isEmpty);
    expect(open(WorkspacePermission.values.toSet(), {WorkspaceFeature.multiSite}), isEmpty);
  });
}
