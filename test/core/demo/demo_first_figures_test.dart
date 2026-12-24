// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures the Overview puts first, in the Demo: each says the number of the list its tile opens, and a business of
// the Demo shows four of them that have an answer.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/providers/business_receivables_providers.dart';
import 'package:deskilo/features/money/providers/customer_quote_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/features/workspace/domain/kpi_overview.dart';
import 'package:deskilo/features/workspace/providers/overview_kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

void main() {
  for (final space in ['practice', 'studio']) {
    testWidgets('$space: each figure says what its list says, and the Overview shows four', (tester) async {
      final (_, container, router) = await openDemoSpaceAsOwner(tester, space: space, size: const Size(1440, 2400));
      final id = container.read(currentWorkspaceProvider).value!.id;
      final now = container.read(overviewKpiRepositoryProvider);
      Future<OverviewFigure> figure(String kpi) => now.figure(id, kpi, fromMonth: '2000-01', toMonth: '2099-12');

      final owed = (await container.read(businessReceivablesRepositoryProvider).summary(id)).rows;
      expect(
        {for (final a in (await figure(openReceivablesKpiId)).amounts) a.currency: a.minor},
        {for (final r in owed) if (r.receivableCents != 0) r.currency: r.receivableCents},
      );
      final suppliers = await container.read(businessPayablesRepositoryProvider).supplierBalances(id);
      final people = await container.read(businessPayablesRepositoryProvider).memberReimbursements(id);
      expect(
        (await figure(openPayablesKpiId)).amounts.fold(0, (s, a) => s + a.minor),
        suppliers.fold(0, (s, b) => s + b.remainingCents) + people.rows.fold(0, (s, r) => s + r.remainingCents),
      );
      final quotes = await container.read(customerQuoteRepositoryProvider).quotes(id);
      expect(
        (await figure(openQuotesKpiId)).value,
        quotes.where((q) => q.status == QuoteStatus.sent && !q.expired).length,
      );
      expect((await figure(stockBelowMinimumKpiId)).value, (await container.read(stockReorderProvider).low(id)).length);
      expect((await figure(counterTodayKpiId)).value, isNotNull);
      expect((await figure(appointmentsAheadKpiId)).days, 7);

      router.go(Routes.workspaceOverview);
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final first = find.descendant(
        of: find.byKey(const ValueKey('overview-first')),
        matching: find.byWidgetPredicate(
          (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('overview-tile-'),
        ),
      );
      expect(first, findsNWidgets(4));
      expect(find.text('Not available'), findsNothing);

      if (space != 'practice') return;
      await tester.tap(find.byKey(const ValueKey('overview-tile-$appointmentsAheadKpiId')));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(router.state.uri.toString(), '/calendar?board=sessions');
    });
  }
}
