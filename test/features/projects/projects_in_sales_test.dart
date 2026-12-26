// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S1) -- the projects are reached from Sales: the Sales group's entry
// Projects, beside the quotes and the orders, goes to /money/projects for a
// person who issues invoices where standalone invoicing is on, and stays away
// from anyone else. The old ways in (a Projects button on the calendar and on
// the quotes page) are gone: neither page offers one.
import 'package:deskilo/app/shell/shell_drawer_entries.dart';
import 'package:deskilo/app/shell/shell_sales_entries.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import '../../helpers/screens/business_calendar.dart';

/// The Sales entries offered for [features] and [permissions], and where a
/// tap on each goes.
Future<(List<DrawerEntry>, List<String>)> _sales(
  WidgetTester tester, {
  required Set<WorkspaceFeature> features,
  required Set<WorkspacePermission> permissions,
}) async {
  late List<DrawerEntry> sales;
  final went = <String>[];
  await pumpApp(
    tester,
    Builder(
      builder: (context) {
        sales = DrawerEntries(
          context: context,
          features: features,
          permissions: permissions,
          accountMenu: false,
          permanent: false,
          visibleBranches: const [],
          tabTitles: const [],
          currentIndex: 0,
          onBranch: (_) {},
          go: (path, {bool push = true}) => went.add(path),
          openToPay: () {},
          openBankStatements: () {},
        ).salesPages();
        return const SizedBox();
      },
    ),
  );
  return (sales, went);
}

const _selling = {
  WorkspaceFeature.billingCustomers,
  WorkspaceFeature.invoicing,
  WorkspaceFeature.standaloneInvoicing,
  WorkspaceFeature.customerQuotes,
  WorkspaceFeature.salesOrders,
};

void main() {
  testWidgets('Sales offers Projects, which goes to the projects list', (tester) async {
    final (sales, went) = await _sales(
      tester,
      features: _selling,
      permissions: const {WorkspacePermission.issueInvoices},
    );
    final projects = sales.singleWhere((e) => e.key == 'drawer-projects');
    expect(projects.route, Routes.moneyProjects);
    projects.onTap();
    expect(went, [Routes.moneyProjects]);
    final keys = [for (final e in sales) e.key];
    expect(keys.indexOf('drawer-projects'), keys.indexOf('drawer-quotes') + 2, reason: 'after the quotes and the orders');
  });

  testWidgets('without the right to issue invoices, or without standalone '
      'invoicing, there is no Projects entry', (tester) async {
    final (reader, _) = await _sales(
      tester,
      features: _selling,
      permissions: const {WorkspacePermission.viewFinances},
    );
    expect(reader.where((e) => e.key == 'drawer-projects'), isEmpty);
    final (noStandalone, _) = await _sales(
      tester,
      features: const {WorkspaceFeature.invoicing, WorkspaceFeature.customerQuotes},
      permissions: const {WorkspacePermission.issueInvoices},
    );
    expect(noStandalone.where((e) => e.key == 'drawer-projects'), isEmpty);
  });

  testWidgets('the calendar offers no Projects button any more', (tester) async {
    await pumpBusinessCalendar(tester, query: '?board=mine');
    expect(find.byKey(const ValueKey('projects-button')), findsNothing);
    expect(find.byIcon(Icons.work_outline), findsNothing);
  });
}
