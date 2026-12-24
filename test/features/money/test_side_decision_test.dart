// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner of a business that only ever was a test side goes on alone there: the bill of theirs that would wait for
// Marc is approved by themselves, the page says who would decide live, and the history says where it was decided.
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_claims.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_payables.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'decide_alone_kit.dart';

/// An open claim of the reader's own, which Marc would settle on the live side.
const _claim = PurchaseObligation(
  creditorKind: CreditorKind.member,
  id: 'o1',
  purchaseId: 'own',
  creditorId: 'member-1',
  amountCents: 5000,
  currency: 'EUR',
  appliedCents: 0,
  remainingCents: 4000,
  paidCents: 1000,
  mine: true,
  own: ObligationOwn(
    rule: OwnDecisionRule.testSide,
    offsetRule: OwnDecisionRule.testSide,
    live: (who: ['Marc'], more: 1),
  ),
  allocations: [SettlementAllocation(id: 'a1', isReversal: false, amountCents: 1000, method: 'cash', reference: '')],
);

/// Shows [body] over the purchases of [repo].
Future<void> _show(WidgetTester tester, Widget body, {FakePurchaseRepository? repo}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [purchaseRepositoryProvider.overrideWithValue(repo ?? FakePurchaseRepository())],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: body)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  final en = AppLocalizationsEn();
  const marcAndOne = 'On the live side another person decides: Marc and 1 more person';

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at ${width.toInt()} the owner approves their own bill beside Marc', (tester) async {
      tester.view.physicalSize = Size(width, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final business = OwnBusiness()
        ..testSide = true
        ..others = ['Marc'];
      await business.open(tester, Entrance.page);
      expect(find.text('Approve as the second person (test side)'), findsOneWidget);
      expect(find.text('On the live side another person decides: Marc'), findsOneWidget);
      expect(waitingFor, findsNothing);
      expect(rejectButton, findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(approveButton);
      await tester.tap(approveButton);
      await tester.pumpAndSettle();
      expect(business.state, isNot(PurchaseState.pending));
      expect(find.text(en.testSideHistoryTitle), findsOneWidget);
      expect(find.textContaining(en.testSideDecidedAlone), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the same bill on the live side still waits for Marc', (tester) async {
    final business = OwnBusiness()..others = ['Marc'];
    await business.open(tester, Entrance.page);
    expect(approveButton, findsNothing);
    expect(waitingFor, findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-live-decides')), findsNothing);
  });

  testWidgets('an own claim is reversed there, with who would do it live', (tester) async {
    await _show(
      tester,
      const PurchaseClaimsSection(workspaceId: 'ws', claims: [_claim], canPay: true, canRelease: true),
    );
    expect(find.text(en.testSideAction(en.purchasesReverseAction)), findsOneWidget);
    expect(find.text(marcAndOne), findsOneWidget);
  });

  testWidgets('an own payable is paid there, with who would do it live', (tester) async {
    await _show(
      tester,
      PurchasePayablesView(workspaceId: 'ws', canPay: true, canOffset: true, onOpen: (_) async {}),
      repo: FakePurchaseRepository()..payables.add(PayableRow(obligation: _claim, purchase: OwnBusiness.bill.summary)),
    );
    expect(find.byTooltip(en.testSideAction(en.purchasesPayAction)), findsOneWidget);
    expect(find.textContaining(marcAndOne), findsOneWidget);
  });

  test('the server\'s words for it are read', () {
    final state = PurchaseDecisionState.fromJson({
      'revision': 1,
      'rule': 'test_side',
      'can_approve': true,
      'can_reject': true,
      'live': {
        'who': ['Marc'],
        'more': 1,
      },
      'history': [
        {'id': 'e', 'what': 'bill_approved', 'amount_cents': 1, 'currency': 'EUR', 'at': '2026-11-02T09:00:00Z', 'who': 'Olga', 'test_side': true},
        {'id': 'f', 'what': 'bill_approved', 'amount_cents': 1, 'currency': 'EUR', 'at': '2026-11-02T09:00:00Z', 'who': 'Olga'},
      ],
    });
    expect((state.rule, state.live.who.single, state.live.more), (OwnDecisionRule.testSide, 'Marc', 1));
    expect([for (final h in state.history) h.testSide], [true, false]);
  });
}
