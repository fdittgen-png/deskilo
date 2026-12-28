// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page behind "Complete the transport papers" on What needs you: it lists the invoices concerned, and each opens.
import 'package:deskilo/features/money/domain/goods_proof.dart';
import 'package:deskilo/features/money/presentation/invoicing/goods_proofs_waiting_screen.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart' show goodsProofsRepositoryProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/help_symbol.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Answers the list of invoices that lack papers; nothing else is asked here.
class _Waiting extends Fake implements GoodsProofsRepository {
  _Waiting(this.rows);

  List<InvoiceProofsWaiting> rows;
  bool fails = false;

  @override
  Future<List<InvoiceProofsWaiting>> missing(String workspaceId) async => fails ? throw StateError('no answer') : rows;
}

final _rows = <InvoiceProofsWaiting>[
  (invoiceId: 'F-1', number: '2026-0001', customer: 'Hafen GmbH', day: DateTime.utc(2026, 2, 10), due: true),
  (invoiceId: 'F-2', number: '2026-0002', customer: 'Bergbau AG', day: DateTime.utc(2026, 1, 20), due: false),
];

/// Opens the page over [proofs]; an invoice opens as its id.
Future<void> _open(WidgetTester tester, _Waiting proofs) async {
  await pumpApp(
    tester,
    null,
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      goodsProofsRepositoryProvider.overrideWithValue(proofs),
    ],
    router: GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const GoodsProofsWaitingScreen()),
      GoRoute(path: '/invoices/:id', builder: (_, state) => Text('invoice ${state.pathParameters['id']}')),
    ]),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('each invoice stands with its customer and its day, and opens', (tester) async {
    await _open(tester, _Waiting(_rows));
    expect(helpSymbol('Invoices without all transport papers', 'user.money.goods-proofs'), findsOneWidget);
    expect(find.textContaining(RegExp(r'To have by .*10')), findsOneWidget);
    expect(find.textContaining(RegExp(r'Delivered on .*20')), findsOneWidget);
    expect(find.textContaining('Hafen GmbH'), findsOneWidget);
    await tester.tap(find.text('2026-0002'));
    await tester.pumpAndSettle();
    expect(find.text('invoice F-2'), findsOneWidget);
  });

  testWidgets('a failed read offers another try, and an empty list says so', (tester) async {
    final proofs = _Waiting(const [])..fails = true;
    await _open(tester, proofs);
    expect(find.text('No invoice lacks transport papers.'), findsNothing);
    proofs.fails = false;
    await tester.tap(find.byKey(const ValueKey('goods-proofs-waiting-retry')));
    await tester.pumpAndSettle();
    expect(find.text('No invoice lacks transport papers.'), findsOneWidget);
  });
}
