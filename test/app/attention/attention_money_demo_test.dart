// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money's work on What needs you, walked in the Demo's first business. The
// owner meets the seeded examples of every money source whose Demo repository
// holds data, each said as its screen counts it: the invoicing lines are the
// To do card's entries, the purchase documents line the approvals badge. An
// administrator meets only the work their role may act on, a member none.
import 'package:deskilo/features/money/domain/billing_run_overview.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home.dart';
import 'package:deskilo/features/money/providers/billing_run_overview_providers.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/attention_sources.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_practice_owner_walk.dart';

/// The money sources this checkpoint registers.
const _moneySources = {
  'invoicing',
  'reversals',
  'purchaseApprovals',
  'settlementReviews',
  'eInvoiceInbox',
  'bankLines',
  'vatReturns',
  'accountingConnections',
  'openClassPlaces',
};

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Opens the Demo's first business as [persona], on What needs you, and
/// reads its lines.
Future<(ProviderContainer, GoRouter, List<Attention>)> _open(
  WidgetTester tester,
  String persona,
) async {
  final (_, container, router) = await openDemoSpaceAsOwner(
    tester,
    space: 'pezenas',
    persona: persona,
    size: const Size(1440, 900),
  );
  final keep = container.listen(attentionProvider, (_, _) {});
  addTearDown(keep.close);
  router.go('/attention');
  await _settle(tester);
  return (container, router, await container.read(attentionProvider.future));
}

/// The lines [id]'s source gives now, before doubles are removed.
Future<List<Attention>> _sourceLines(
  ProviderContainer container,
  String id,
) async {
  final source = container
      .read(attentionSourcesProvider)
      .singleWhere((s) => s.id == id);
  final probe = FutureProvider<List<Attention>>(source.lines);
  final keep = container.listen(probe, (_, _) {});
  addTearDown(keep.close);
  return container.read(probe.future);
}

void main() {
  testWidgets('the owner meets every seeded money source, each counted as its '
      'own screen counts it', (tester) async {
    final (container, router, lines) = await _open(tester, 'owner');
    expect(
      {for (final l in lines) l.source},
      containsAll(const [
        'invoicing',
        'purchaseApprovals',
        'settlementReviews',
        'eInvoiceInbox',
        'bankLines',
        'vatReturns',
      ]),
    );
    expect(
      lines.where((l) => l.action == AttentionAction.retryRead),
      isEmpty,
      reason: 'every part of the Demo reads',
    );
    // The screen words every line: no key is printed.
    expect(find.text('Decide on 2 purchase documents'), findsOneWidget);

    // The purchase documents: the approvals badge's own read.
    final workspaceId = container.read(currentWorkspaceProvider).value!.id;
    final page = await container.read(
      purchaseApprovalPageProvider((workspaceId: workspaceId, after: null))
          .future,
    );
    expect(
      lines.singleWhere((l) => l.source == 'purchaseApprovals').count,
      page.count,
    );

    // The invoicing lines: the entries of the To do card /invoices draws.
    router.go('/invoices');
    await _settle(tester);
    final todos = tester
        .widget<InvoicingHome>(find.byType(InvoicingHome))
        .data
        .todos;
    expect(todos, isNotEmpty);
    final card = {
      for (final t in todos) ...{
        if (t.tally.count > 0) t.kind.name: t.tally.count,
        if (t.credits.count > 0) 'creditNotes': t.credits.count,
      },
    };
    final said = {
      for (final l in await _sourceLines(container, 'invoicing'))
        l.action == AttentionAction.issue ? 'invoiceTheMonth' : l.subject:
            l.count,
    };
    expect(said, card);
  });

  testWidgets('failed runs and planned expenses have a line of their own, counted alike on both, beside the invoices', (
    tester,
  ) async {
    final (journey, container, router) = await openDemoSpaceAsOwner(
      tester,
      space: 'pezenas',
      persona: 'owner',
      size: const Size(1440, 900),
    );
    const failed = NotIssued(
      memberId: null,
      name: '',
      kind: NotIssuedKind.invoiceRun,
      subjectId: 'ws-1',
      period: '2026-05',
      reason: NotIssuedReason.serverFault,
    );
    final money = journey.fixture.money;
    money.runOverview = BillingRunOverview(
      notIssued: money.runOverview.notIssued,
      expenses: const [failed],
      failedRuns: const [failed],
    );
    container.invalidate(billingRunOverviewProvider);
    router.go('/invoices');
    await _settle(tester);
    final card = {
      for (final t in tester.widget<InvoicingHome>(find.byType(InvoicingHome)).data.todos) t.kind.name: t.tally.count,
    };
    expect((card['notIssued'], card['notThrough']), (1, 2));
    final said = {for (final l in await _sourceLines(container, 'invoicing')) l.subject: l.count};
    expect((said['notIssued'], said['notThrough']), (1, 2));
  });

  testWidgets('an administrator meets only the money work their role may act '
      'on', (tester) async {
    final (container, _, lines) = await _open(tester, 'admin');
    final held = container.read(myPermissionsProvider);
    final features = container.read(enabledFeaturesSyncProvider);
    final byId = {
      for (final s in container.read(attentionSourcesProvider)) s.id: s,
    };
    final money = [
      for (final l in lines)
        if (_moneySources.contains(l.source)) l,
    ];
    expect(money, isNotEmpty);
    for (final line in money) {
      expect(
        byId[line.source]!.opensFor(features, held),
        isTrue,
        reason: '${line.source} is shown to someone who may not act on it',
      );
    }
    expect(
      {for (final l in money) l.source},
      isNot(contains('vatReturns')),
      reason: 'only the owner files a VAT return',
    );
  });

  testWidgets('a member meets no money work of the business', (tester) async {
    final (_, _, lines) = await _open(tester, 'member');
    expect(lines.where((l) => _moneySources.contains(l.source)), isEmpty);
  });
}
