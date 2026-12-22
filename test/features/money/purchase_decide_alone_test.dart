// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of one's own bill: a read that failed, the amount changed from there, what was decided alone, a phone and a
// desk, the keyboard and a screen reader; and the same rule on the claims and the payables.
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/own_decision.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/own_decision_words.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_claims.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_payables.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'decide_alone_kit.dart';

PurchaseObligation _claim({ObligationOwn? own, bool mine = true, ObligationState state = ObligationState.open}) =>
    PurchaseObligation(
      id: 'o1',
      purchaseId: 'p1',
      creditorKind: CreditorKind.member,
      creditorId: 'member-1',
      amountCents: 5000,
      currency: 'EUR',
      appliedCents: 0,
      remainingCents: 4000,
      paidCents: 1000,
      state: state,
      mine: mine,
      own: own,
      allocations: const [
        SettlementAllocation(id: 'a1', isReversal: false, amountCents: 1000, method: 'cash', reference: ''),
      ],
    );

Future<void> _pump(WidgetTester tester, Widget body, [FakePurchaseRepository? repo]) => tester.pumpWidget(
  ProviderScope(
    key: UniqueKey(),
    overrides: [
      purchaseRepositoryProvider.overrideWithValue(repo ?? FakePurchaseRepository()),
      memberLabelsProvider.overrideWithValue({'member-1': 'Olga'}),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: body)),
    ),
  ),
);

void main() {
  final en = AppLocalizationsEn();

  for (final entrance in Entrance.values) {
    testWidgets('a failed read is said and offers no decision until it answers, from the ${entrance.name}', (tester) async {
      final business = OwnBusiness()..failing = true;
      await business.open(tester, entrance);
      expect(approveButton, findsNothing);
      expect(rejectButton, findsNothing);
      business.failing = false;
      await tester.tap(find.byKey(const ValueKey('purchase-decision-retry')));
      await tester.pumpAndSettle();
      expect(approveButton, findsOneWidget);
    });
  }

  testWidgets('somebody who joined since the page was read keeps the decision from being sent', (tester) async {
    final business = OwnBusiness();
    await business.open(tester, Entrance.page);
    business.others = ['Marc'];
    await tester.tap(approveButton);
    await tester.pumpAndSettle();
    expect(business.state, PurchaseState.pending);
    expect(find.text('Waiting for: Marc'), findsOneWidget);
    expect(approveButton, findsNothing);
  });

  testWidgets('the amount is changed in its own sheet, which comes back to the bill', (tester) async {
    final business = OwnBusiness()..others = ['Marc'];
    await business.open(tester, Entrance.page);
    await tester.tap(find.byKey(const ValueKey('purchase-allow-limit')));
    await tester.pumpAndSettle();
    expect(find.text(en.settingHintPurchaseSingleApproval), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('setting-value')), '3000');
    await tester.tap(find.byKey(const ValueKey('setting-save')));
    await tester.pumpAndSettle();
    expect(await business.limit(), 3000);
    expect(waitingFor, findsNothing);
    expect(approveButton, findsOneWidget);
  });

  testWidgets('what was decided alone stays on the page of the bill', (tester) async {
    final business = OwnBusiness();
    await business.open(tester, Entrance.page);
    await tester.tap(approveButton);
    await tester.pumpAndSettle();
    expect(approveButton, findsNothing);
    expect(find.text(en.decideHistoryTitle), findsOneWidget);
    expect(find.textContaining('Bill approved · '), findsOneWidget);
    expect(find.textContaining('Olga · '), findsOneWidget);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('at ${width.toInt()} both faces fit, in the longest language, and are named', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final semantics = tester.ensureSemantics();
      final business = OwnBusiness();
      await business.open(tester, Entrance.page, locale: const Locale('fr'));
      expect(tester.takeException(), isNull);
      expect(tester.getRect(approveButton).right, lessThanOrEqualTo(width));
      await business.open(tester, Entrance.page);
      expect(
        tester.getSemantics(approveButton),
        isSemantics(label: 'Approve (you are the only one who can)', isButton: true, isEnabled: true),
      );
      business.others = ['Marc', 'Ines', 'Jonas', 'Aline', 'Boris', 'Clara', 'Denis'];
      await business.open(tester, Entrance.page, locale: const Locale('de'));
      expect(tester.takeException(), isNull);
      expect(find.text('Wartet auf: Aline, Boris, Clara, Denis, Ines und 2 weitere Personen'), findsOneWidget);
      semantics.dispose();
    });
  }

  testWidgets('the keyboard alone approves', (tester) async {
    final business = OwnBusiness();
    await business.open(tester, Entrance.page);
    for (var i = 0; i < 30 && !Focus.of(tester.element(find.text('Approve (you are the only one who can)'))).hasFocus; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(business.state, PurchaseState.approved);
  });

  testWidgets('one\'s own claim: reversed when alone, waiting otherwise', (tester) async {
    Widget claims(ObligationOwn own) =>
        PurchaseClaimsSection(workspaceId: 'ws', claims: [_claim(own: own)], canPay: true, canRelease: true);
    await _pump(tester, claims(const ObligationOwn(rule: OwnDecisionRule.sole, offsetRule: OwnDecisionRule.sole)));
    expect(find.text(en.decideAloneAction(en.purchasesReverseAction)), findsOneWidget);
    await _pump(tester, claims(const ObligationOwn(waits: (who: ['Marc'], more: 0))));
    expect(find.byKey(const ValueKey('allocation-reverse-a1')), findsNothing);
    expect(find.text('Waiting for: Marc'), findsOneWidget);
  });

  testWidgets('the payables offer what the reader may do with their own', (tester) async {
    final pay = find.byKey(const ValueKey('payable-pay-o1'));
    final offset = find.byKey(const ValueKey('payable-offset-o1'));
    Future<void> show(PurchaseObligation claim) async {
      final repo = FakePurchaseRepository()
        ..payables.add(PayableRow(obligation: claim, purchase: OwnBusiness.bill.summary));
      await _pump(tester, PurchasePayablesView(workspaceId: 'ws', canPay: true, canOffset: true, onOpen: (_) async {}), repo);
      await tester.pumpAndSettle();
    }

    await show(_claim(own: const ObligationOwn(rule: OwnDecisionRule.sole, offsetRule: OwnDecisionRule.sole)));
    expect(find.byTooltip(en.decideAloneAction(en.purchasesPayAction)), findsOneWidget);
    expect(find.byTooltip(en.decideAloneAction(en.purchasesOffsetAction)), findsOneWidget);
    // somebody else records payments, but nobody else also issues invoices
    await show(_claim(own: const ObligationOwn(offsetRule: OwnDecisionRule.sole, waits: (who: ['Marc'], more: 0))));
    expect(pay, findsNothing);
    expect(offset, findsOneWidget);
    expect(find.textContaining('Waiting for: Marc'), findsOneWidget);
    // an own claim of which the server says nothing more is another person's to settle
    await show(_claim());
    expect(pay, findsNothing);
    expect(offset, findsNothing);
    await show(_claim(mine: false));
    expect(find.byTooltip(en.purchasesPayAction), findsOneWidget);
  });

  test('the server\'s answers are read, and a word this app does not know lifts nothing', () {
    final state = PurchaseDecisionState.fromJson({
      'revision': 2, 'rule': 'tomorrow', 'can_approve': false, 'can_reject': false, 'limit': 0, 'may_set_limit': true,
      'who': ['Marc'], 'more': 1,
      'history': [
        {'id': 'e', 'what': 'bill_approved', 'amount_cents': 266400, 'currency': 'EUR', 'at': '2026-11-02T09:00:00Z', 'who': null},
      ],
    });
    expect((state.rule, state.canApprove, state.maySetLimit, state.revision), (null, false, true, 2));
    expect(decisionPeople(en, state.waits), 'Marc and 1 more person');
    expect((state.history.single.who, state.history.single.amountCents), ('', 266400));
    expect(decisionWaitingText(en, noDecisionWaits), en.decideNobody);
    expect(SoleDecisionKind.nameOf('something_new'), 'other');
    expect(en.soleDecisionWhat('other'), 'Decided');
  });

  test('the Demo measures the amount in the business\'s own currency only', () async {
    Future<String?> refusal(String currency, List<String> others) async {
      final r = OwnBusiness()..others = others;
      await r.settings.setValue(workspaceId: 'ws', key: ownLimit.key, value: 1000);
      r.purchases.payables.add(
        PayableRow(
          obligation: PurchaseObligation(
            id: 'c', purchaseId: 'p', creditorKind: CreditorKind.member, creditorId: 'member-1', amountCents: 5000,
            currency: currency, appliedCents: 0, remainingCents: 5000,
          ),
          purchase: OwnBusiness.bill.summary,
        ),
      );
      try {
        await r.purchases.recordReimbursement(
          'ws',
          ReimbursementCommand(
            obligationId: 'c', amountCents: 5000, revision: 1, requestId: 'q', paidOn: DateTime(2026, 11, 2),
            method: PaymentMethod.cash, reference: '',
          ),
        );
        return null;
      } on PostgrestException catch (e) {
        return e.code;
      }
    }

    expect(await refusal('EUR', ['Marc']), null);
    expect(await refusal('USD', ['Marc']), 'DKX11');
    expect(await refusal('USD', []), null);
  });
}
