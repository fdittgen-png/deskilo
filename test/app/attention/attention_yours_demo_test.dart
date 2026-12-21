// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The person's own work on What needs you ("Yours"), walked in the Demo's
// first business. A plain member meets only their own work: the documents
// they still owe this business, counted as Me's Needs attention counts them
// for it. An administrator meets their own work beside the business's. The
// Demo seeds no class place offered and no booking without an answer, and
// gives message requests only to the people who answer the business's, so
// those parts show where the Demo holds them and nowhere else.
import 'package:deskilo/features/me/application/personal_overview.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:deskilo/features/workspace/domain/attention.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_practice_owner_walk.dart';

/// The sources of the person's own work.
const _yours = {
  'placeOffers',
  'lostBookings',
  'myDocuments',
  'messageRequests',
  'assistantAccess',
};

/// Lets the Demo's reads settle.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Opens the Demo's first business as [persona], on What needs you, and
/// reads its lines.
Future<(ProviderContainer, List<Attention>)> _open(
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
  return (container, await container.read(attentionProvider.future));
}

/// How many documents Me's Needs attention lists for the business open in
/// [container]: its own rule (unpaid, production, each once), applied to
/// the same documents and kept to this business.
int _meCountsHere(ProviderContainer container) {
  final here = container.read(financeCurrentTargetProvider)!.financeKey;
  final owed = container
      .read(financeOverviewProvider)
      .value!
      .production(container.read(financeDevelopmentWorkspaceIdsProvider))
      .payable;
  return attentionItems(
    documents: [
      for (final d in owed)
        OwedDocument(
          id: d.id,
          workspaceId: d.networkId,
          workspaceName: d.workspaceName,
          number: d.number,
          remainingCents: d.remainingCents,
          currency: d.currency,
        ),
    ],
  ).where((i) => i.document?.workspaceId == here).length;
}

void main() {
  testWidgets('a plain member meets only their own work: the documents they '
      'owe this business, as Me counts them', (tester) async {
    final (container, lines) = await _open(tester, 'member');
    expect(
      lines.where((l) => l.action == AttentionAction.retryRead),
      isEmpty,
      reason: 'every part of the Demo reads',
    );
    expect(lines, isNotEmpty);
    expect(lines.map((l) => l.kind), everyElement(AttentionKind.yours));
    final documents = lines.singleWhere((l) => l.source == 'myDocuments');
    expect(documents.count, _meCountsHere(container));
    expect(find.text('Pay ${documents.count} documents of yours'), findsOneWidget);
    expect(find.text('Yours · ${lines.length}'), findsOneWidget);
  });

  testWidgets("an administrator meets their own work after the business's",
      (tester) async {
    final (container, lines) = await _open(tester, 'admin');
    final mine = [
      for (final l in lines)
        if (_yours.contains(l.source)) l,
    ];
    expect(
      {for (final l in mine) l.source},
      containsAll(const ['myDocuments', 'messageRequests']),
    );
    expect(
      mine.singleWhere((l) => l.source == 'myDocuments').count,
      _meCountsHere(container),
    );
    // Ranked: the business's work first, the person's own last.
    final firstMine = lines.indexWhere((l) => l.kind == AttentionKind.yours);
    expect(firstMine, greaterThan(0));
    expect(
      lines.skip(firstMine).map((l) => l.kind),
      everyElement(AttentionKind.yours),
    );
  });
}
