// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5235 -- the commitment match dialog keeps the bill and the line a person chose: only the lessor's bills are
// offered (two of the same reference told apart by their date), a bill of several lines needs its line chosen and
// that line is sent, never line 1 by default; a read that failed says so and is tried again in place; two presses
// while a save runs make one write, and the dialog cannot be closed under it.
import 'dart:async';

import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:deskilo/features/money/domain/lease_match.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/lease_commitments_sheet.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

CommitmentOccurrence _january() => CommitmentOccurrence(
  id: 'o1',
  dueOn: DateTime(2026),
  expectedCents: 100000,
  matchedCents: 0,
);

PurchaseDetail _bill(
  String id, {
  required String supplier,
  String reference = 'R-JAN',
  DateTime? on,
  List<PurchaseLine> lines = const [PurchaseLine(lineNo: 1, description: 'Rent', grossCents: 105000)],
}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: id,
    kind: PurchaseKind.bill,
    state: PurchaseState.approved,
    category: 'Rent',
    reference: reference,
    currency: 'EUR',
    grossCents: lines.fold(0, (sum, l) => sum + l.grossCents),
    supplierId: supplier,
    originalDate: on,
  ),
  revision: 1,
  lines: lines,
  sources: const [],
  supplierName: supplier == 'lessor' ? 'SCI Les Halles' : 'Autre SARL',
);

/// Records each match sent; [gate] holds a save in flight until completed.
class _Commitments extends FakeLeaseCommitmentRepository {
  _Commitments() : super({'L': [_january()]});

  final sent = <CommitmentMatchCommand>[];
  Completer<void>? gate;

  @override
  Future<void> matchCommitments(String workspaceId, CommitmentMatchCommand command) async {
    sent.add(command);
    await gate?.future;
    return super.matchCommitments(workspaceId, command);
  }
}

/// A bill list whose read fails while [failing].
class _Purchases extends FakePurchaseRepository {
  bool failing = false;

  @override
  Future<List<PurchaseSummary>> fetchPurchases(String workspaceId) async {
    if (failing) throw StateError('offline');
    return super.fetchPurchases(workspaceId);
  }
}

Future<void> _open(WidgetTester tester, _Commitments commitments, _Purchases purchases, double width) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        leaseCommitmentRepositoryProvider.overrideWithValue(commitments),
        purchaseRepositoryProvider.overrideWithValue(purchases),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: LeaseCommitmentsView(
              workspaceId: 'ws',
              leaseId: 'L',
              currencyCode: 'EUR',
              canMatch: true,
              lessorSupplierId: 'lessor',
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('commitment-match-add-o1')));
  await tester.pumpAndSettle();
}

FilledButton _save(WidgetTester tester) => tester.widget<FilledButton>(find.byKey(const ValueKey('match-save')));

Future<void> _pickBill(WidgetTester tester, String text) async {
  await tester.tap(find.byKey(const ValueKey('match-bill')));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(text).last);
  await tester.pumpAndSettle();
}

void main() {
  test('the rules: the lessor\'s bills only, the line chosen or the only one, the smaller amount', () {
    final bills = [
      _bill('a', supplier: 'lessor').summary,
      _bill('b', supplier: 'other').summary,
    ];
    expect(eligibleLeaseBills(bills, currency: 'EUR', lessorSupplierId: 'lessor').map((b) => b.id), ['a']);
    expect(eligibleLeaseBills(bills, currency: 'EUR').length, 2, reason: 'a contract naming no lessor');
    expect(eligibleLeaseBills(bills, currency: 'CHF', lessorSupplierId: 'lessor'), isEmpty);
    const two = [
      PurchaseLine(lineNo: 3, description: 'Rent', grossCents: 90000),
      PurchaseLine(lineNo: 7, description: 'Charges', grossCents: 15000),
    ];
    expect(leaseMatchLine(two, null), isNull, reason: 'never line 1 by default');
    expect(leaseMatchLine(two, 7), 7);
    expect(leaseMatchLine(two, 1), isNull, reason: 'a line the bill does not have is no choice');
    expect(leaseMatchLine(const [PurchaseLine(lineNo: 4, description: 'Rent', grossCents: 1)], null), 4);
    expect(leaseMatchSuggestion(occurrenceRemainingCents: 100000, lineGrossCents: 15000), 15000);
    expect(leaseMatchSuggestion(occurrenceRemainingCents: 40000, lineGrossCents: 90000), 40000);
  });

  for (final width in [390.0, 1366.0]) {
    testWidgets('at $width only the lessor\'s bills, told apart by date; a bill of two lines sends the line chosen', (
      tester,
    ) async {
      final commitments = _Commitments();
      final purchases = _Purchases()
        ..add(_bill('b-jan', supplier: 'lessor', on: DateTime(2026, 1, 2)))
        ..add(_bill('b-feb', supplier: 'lessor', on: DateTime(2026, 2, 2), lines: const [
          PurchaseLine(lineNo: 3, description: 'Rent', grossCents: 90000),
          PurchaseLine(lineNo: 7, description: 'Charges', grossCents: 15000),
        ]))
        ..add(_bill('b-other', supplier: 'other', reference: 'X-OTHER'));
      await _open(tester, commitments, purchases, width);

      await tester.tap(find.byKey(const ValueKey('match-bill')));
      await tester.pumpAndSettle();
      expect(find.textContaining('X-OTHER'), findsNothing, reason: 'another supplier\'s bill is never offered');
      expect(find.textContaining('Jan 2, 2026'), findsWidgets, reason: 'two R-JAN bills read apart by their date');
      await tester.tap(find.textContaining('Feb 2, 2026').last);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('match-bill-supplier')), findsOneWidget);
      expect(_save(tester).onPressed, isNull, reason: 'a bill of two lines waits for its line');
      await tester.tap(find.byKey(const ValueKey('match-line')));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('7 · Charges').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('match-save')));
      await tester.pumpAndSettle();

      final sent = commitments.sent.single;
      expect(sent.purchaseId, 'b-feb');
      expect(sent.allocations.single.lineNo, 7, reason: 'the line chosen, never line 1');
      expect(sent.allocations.single.cents, 15000, reason: 'the smaller of the month and the line');
    });
  }

  testWidgets('a failed read of the bills says so and is tried again in place', (tester) async {
    final commitments = _Commitments();
    final purchases = _Purchases()
      ..failing = true
      ..add(_bill('b-jan', supplier: 'lessor'));
    await _open(tester, commitments, purchases, 390);
    expect(find.byKey(const ValueKey('match-bills-failed')), findsOneWidget);
    expect(find.byKey(const ValueKey('match-no-bills')), findsNothing, reason: 'a failure is never "no bills"');
    expect(_save(tester).onPressed, isNull);

    purchases.failing = false;
    await tester.tap(find.byKey(const ValueKey('match-bills-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-bill')), findsOneWidget);
  });

  testWidgets('two presses while a save runs make one write; the dialog stays until it answers', (tester) async {
    final commitments = _Commitments()..gate = Completer<void>();
    final purchases = _Purchases()..add(_bill('b-jan', supplier: 'lessor'));
    await _open(tester, commitments, purchases, 1366);
    await _pickBill(tester, 'R-JAN');
    expect(find.byKey(const ValueKey('match-line-single')), findsOneWidget, reason: 'the only line is named');

    await tester.tap(find.byKey(const ValueKey('match-save')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('match-save')), warnIfMissed: false);
    await tester.pump();
    expect(commitments.sent, hasLength(1));
    expect(_save(tester).onPressed, isNull);
    expect(
      tester.widget<TextButton>(find.byKey(const ValueKey('match-cancel'))).onPressed,
      isNull,
      reason: 'closing under a save in flight would lose its answer',
    );

    commitments.gate!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('match-save')), findsNothing, reason: 'accepted, the dialog closes');
    final january = (await commitments.fetchCommitments('ws', 'L')).occurrences.single;
    expect(january.matchedCents, 100000, reason: 'matched once');
  });
}
