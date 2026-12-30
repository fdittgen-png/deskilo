// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The To-pay page: what is still to pay stands first and is reached to the end, what is paid stands closed below it.
import 'dart:convert';

import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/realtime/invalidation_registry.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/money/data/supabase_purchase_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/to_pay.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/realtime_invalidations.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Purchases that remember which list was asked for and can refuse or hold back an amount.
class _Asked extends FakePurchaseRepository {
  final asked = <ToPayQuestion>[];

  /// No page after the first one can be read.
  bool noMore = false;

  /// The server could not sum what is owed.
  bool unknownTotal = false;

  @override
  Future<ToPayPage> fetchToPay(String workspaceId, ToPayQuestion question, {ToPayCursor? after}) async {
    asked.add(question);
    if (noMore && after != null) throw StateError('no more');
    final page = await super.fetchToPay(workspaceId, question, after: after);
    if (!unknownTotal) return page;
    return ToPayPage(
      rows: page.rows,
      next: page.next,
      totals: [for (final t in page.totals) ToPayTotal(kind: t.kind, currency: t.currency, count: t.count)],
    );
  }
}

/// A bill of [supplier] over 10.00 with [left] cents left, due on [due], the rest paid on [paidOn].
PayableRow _bill(String id, {String supplier = 's1', int left = 1000, DateTime? due, DateTime? paidOn, ObligationState state = ObligationState.open}) =>
    PayableRow(
      obligation: PurchaseObligation(
        id: id,
        purchaseId: 'p-$id',
        creditorKind: CreditorKind.supplier,
        creditorId: supplier,
        creditorName: 'Supplier $supplier',
        amountCents: 1000,
        currency: 'EUR',
        appliedCents: 0,
        remainingCents: left,
        paidCents: 1000 - left,
        dueOn: due,
        state: state,
        allocations: [
          if (paidOn != null)
            SettlementAllocation(id: 'a-$id', isReversal: false, amountCents: 1000 - left, method: 'cash', reference: '', paidOn: paidOn),
        ],
      ),
      purchase: PurchaseSummary(
        id: 'p-$id', kind: PurchaseKind.bill, state: PurchaseState.approved, category: '', reference: id, currency: 'EUR', grossCents: 1000),
    );

/// Shows the To-pay page of [repo], of one supplier when [supplierId] names it.
Future<void> _open(WidgetTester tester, FakePurchaseRepository repo, {String? supplierId, bool canPay = false}) async {
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        purchaseRepositoryProvider.overrideWithValue(repo),
        // a saved form reads again what the app reads again
        invalidationLookupProvider.overrideWithValue((table, {scopes}) => InvalidationRegistry(moneyInvalidations).lookup(table)),
        memberLabelsProvider.overrideWithValue({'member-3': 'Robin Vidal'}),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: PurchasesView(workspaceId: 'ws', canCapture: false, canPay: canPay, toPay: true, supplierId: supplierId),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Taps what [key] names, wherever it is on the page.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// The names of the rows shown, from top to bottom.
List<String> _rows(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
    if (tile.key case ValueKey<String>(:final value) when value.startsWith('payable-')) value.substring('payable-'.length),
];

void main() {
  final sixtyPaid = [for (var i = 1; i <= 60; i++) _bill('paid${'$i'.padLeft(2, '0')}', left: 0, paidOn: DateTime(2026, 11).add(Duration(days: i)))];

  testWidgets('sixty paid bills and an old open one: the open one stands first, the paid ones are closed and not read', (tester) async {
    final repo = _Asked()..payables.addAll([...sixtyPaid, _bill('old', supplier: 's2', due: DateTime(2025, 3, 2))]);
    await _open(tester, repo);
    expect(_rows(tester), ['old']);
    expect(find.text('Still to pay: €10.00'), findsOneWidget);
    expect(repo.asked.where((q) => q.list == ToPayList.paid), isEmpty);

    await _tap(tester, 'payables-paid');
    expect(_rows(tester).take(3), ['old', 'paid60', 'paid59'], reason: 'the last paid first');
    expect(_rows(tester), hasLength(51));
    expect(find.textContaining('Paid on Dec 30, 2026'), findsOneWidget);
    await _tap(tester, 'payables-more-paid');
    expect(_rows(tester).toSet(), hasLength(61));
    expect(find.byKey(const ValueKey('payables-more-paid')), findsNothing);
  });

  testWidgets('a supplier with only paid bills owes nothing', (tester) async {
    await _open(tester, _Asked()..payables.addAll([...sixtyPaid, _bill('old', supplier: 's2')]), supplierId: 's1');
    expect(_rows(tester), isEmpty);
    expect(find.byKey(const ValueKey('payables-empty-supplier')), findsOneWidget);
    expect(find.textContaining('Still to pay'), findsNothing);
  });

  testWidgets('every open bill is reached, the total is the one of all, and a page that fails takes nothing away', (tester) async {
    final day = DateTime(2026, 12, 1);
    final repo = _Asked()
      ..payables.addAll([
        for (var i = 10; i < 80; i++) _bill('o$i', due: i.isEven ? day : null),
        _bill('held', due: DateTime(2026, 11, 1), state: ObligationState.held),
        _bill('gone', state: ObligationState.cancelled),
      ])
      ..noMore = true;
    await _open(tester, repo);
    expect(_rows(tester).take(2), ['held', 'o10']);
    expect(find.text('Still to pay: €710.00, €10.00 of it on hold'), findsOneWidget);
    expect(find.text('50 of 71 shown'), findsOneWidget);
    await _tap(tester, 'payables-more-supplier');
    expect(_rows(tester), hasLength(50));
    repo.noMore = false;
    await _tap(tester, 'payables-retry-supplier');
    expect(_rows(tester).toSet(), hasLength(71));
    expect(_rows(tester), isNot(contains('gone')));
  });

  testWidgets('a bill paid in part shows what is left beside the whole amount', (tester) async {
    await _open(tester, _Asked()..payables.add(_bill('part', left: 400, paidOn: DateTime(2026, 11, 2))));
    expect(find.text('€4.00'), findsOneWidget);
    expect(find.text('of €10.00'), findsOneWidget);
  });

  testWidgets('a total nobody could sum is said to be unknown', (tester) async {
    await _open(tester, _Asked()..unknownTotal = true..payables.add(_bill('one')));
    expect(find.text('Total in EUR not known: an amount could not be read'), findsOneWidget);
  });

  testWidgets('a payment taken back puts the bill among the open ones, on the same page', (tester) async {
    tester.view
      ..physicalSize = const Size(900, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = FakePurchaseRepository.demo(today: DateTime(2026, 12, 30));
    final claim = (await repo.fetchPayables('ws')).singleWhere((r) => r.obligation.id == 'demo-claim-2').obligation;
    await repo.recordReimbursement(
      'ws',
      ReimbursementCommand(obligationId: claim.id, amountCents: claim.remainingCents, revision: claim.revision, requestId: 'r1', paidOn: DateTime(2026, 12, 29)),
    );
    await _open(tester, repo, canPay: true);
    expect(_rows(tester), isNot(contains('demo-claim-2')));
    await _tap(tester, 'payables-paid');
    expect(_rows(tester).last, 'demo-claim-2');
    await _tap(tester, 'payable-demo-claim-2');
    final last = (await repo.fetchPayables('ws')).singleWhere((r) => r.obligation.id == 'demo-claim-2').obligation.allocations.last;
    await _tap(tester, 'allocation-reverse-${last.id}');
    await tester.enterText(find.byKey(const ValueKey('reverse-reason')), 'wrong account');
    await _tap(tester, 'reverse-save');
    Navigator.of(tester.element(find.byKey(const ValueKey('purchase-claim-demo-claim-2')))).pop();
    await tester.pumpAndSettle();
    expect(_rows(tester).where((id) => id == 'demo-claim-2'), hasLength(1));
    expect(find.byKey(const ValueKey('payables-empty-paid')), findsOneWidget);
    expect(find.text('of €80.00'), findsOneWidget);
  });

  test('the page of the server is read with its cursor, its day of payment and an unknown sum', () {
    final page = ToPayPage.fromJson({
      'rows': <Object?>[],
      'next': {'day': null, 'created': '2026-12-01T10:00:00.123456+00:00', 'id': 'last'},
      'totals': [
        {'creditor_kind': 'supplier', 'currency': 'EUR', 'count': 2, 'remaining_cents': null, 'held_cents': null},
      ],
    });
    expect(page.next, (day: null, created: '2026-12-01T10:00:00.123456+00:00', id: 'last'));
    expect(page.totals.single.remainingCents, isNull);
  });

  test('the list with the paid ones is read to its end, past two thousand rows', () async {
    var calls = 0;
    final client = SupabaseClient(
      'http://localhost',
      'key',
      authOptions: const AuthClientOptions(autoRefreshToken: false),
      httpClient: MockClient((request) async {
        calls++;
        return http.Response(
          jsonEncode({
            'rows': <Object?>[],
            'next': calls < 25 ? {'created': '2026-01-01T00:00:00Z', 'id': 'row-$calls'} : null,
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        );
      }),
    );
    addTearDown(client.dispose);
    await SupabasePurchaseRepository(client).fetchPayables('ws');
    expect(calls, 25);
  });
}
