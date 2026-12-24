// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4968 -- the controls of purchasing in the app: a supplier invoice reference recorded twice is refused, a payable held
// for its variance is paid only once released with a reason, the refusals read in words, and the held bill offers its
// Release action to a person who approves expenses (success, refusal and recovery).
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/seed/purchasing/demo_purchase_documents.dart';
import 'package:deskilo/core/demo/seed/purchasing/demo_purchase_suppliers.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/money_refusal_words.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_claims.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_payables.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'purchase_bill_form_kit.dart';

const _held = 'demo-payable-demo-bill-held';

FakePurchaseRepository _repo() => FakePurchaseRepository(workspaceId: 'ws')
  ..addHeldBill(
    demoPurchaseDocument(
      'demo-bill-held',
      PurchaseKind.bill,
      PurchaseState.draft,
      demoMeta('TM-1', DateTime(2026, 12, 2), supplier: demoPurchaseSuppliers[3]),
      [demoBought(1, 'Coffee beans', 2592, 20)],
    ),
    'demo-supplier-coffee',
    expectedCents: 1800,
  );

PurchaseObligation _claim(FakePurchaseRepository r) =>
    r.payables.firstWhere((p) => p.obligation.id == _held).obligation;

ReimbursementCommand _pay(PurchaseObligation o, String id) => ReimbursementCommand(
  obligationId: o.id,
  amountCents: o.remainingCents,
  revision: o.revision,
  requestId: id,
  paidOn: DateTime(2026, 12, 10),
  creditorKind: CreditorKind.supplier,
);

Matcher _code(String code) => isA<PostgrestException>().having((e) => e.code, 'code', code);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  test('a held payable decodes with why it is held and what was expected', () {
    final o = PurchaseObligation.fromJson({
      'id': 'o1', 'purchase_id': 'p1', 'creditor_kind': 'supplier', 'creditor_id': 's1', 'amount_cents': 2592,
      'currency': 'EUR', 'state': 'held', 'hold_reason': 'variance', 'hold_expected_cents': 1800,
      'release_reason': '', 'revision': 2, 'paid_cents': 0, 'applied_cents': 0, 'remaining_cents': 2592,
      'allocations': <Object>[],
    });
    expect(o.releasable, isTrue);
    expect(o.payable, isFalse);
    expect(o.hold.expectedCents, 1800);
    expect(claimStatusLabel(en, o, AppFormat.fallback), contains('18.00'));
  });

  test('nothing is paid on a held payable until it is released with a reason, then it is', () async {
    final r = _repo();
    expect(_claim(r).state, ObligationState.held);
    await expectLater(r.recordReimbursement('ws', _pay(_claim(r), 'p1')), throwsA(_code(DkCode.dkx10)));
    await expectLater(
      r.releaseHold('ws', obligationId: _held, revision: _claim(r).revision, reason: '  ', requestId: 'r0'),
      throwsA(_code(DkCode.dkx11)),
    );
    await expectLater(
      r.releaseHold('ws', obligationId: _held, revision: 99, reason: 'agreed', requestId: 'r1'),
      throwsA(_code(DkCode.dk409)),
    );
    final released = await r.releaseHold(
      'ws', obligationId: _held, revision: _claim(r).revision, reason: 'price agreed', requestId: 'r2');
    expect(released.state, ObligationState.open);
    expect(released.hold.releaseReason, 'price agreed');
    expect(
      await r.releaseHold('ws', obligationId: _held, revision: 1, reason: 'price agreed', requestId: 'r2'),
      same(released),
      reason: 'the same request answers the original',
    );
    await expectLater(
      r.releaseHold('ws', obligationId: _held, revision: released.revision, reason: 'again', requestId: 'r3'),
      throwsA(_code(DkCode.dkd01)),
    );
    final paid = await r.recordReimbursement('ws', _pay(_claim(r), 'p2'));
    expect(paid.remainingCents, 0);
  });

  test('the person who made the held bill releases it only below the amount one person decides, or alone', () async {
    var limit = 0;
    var second = true;
    final recorded = <DemoSoleRecord>[];
    final r = _repo()
      ..billMaker['demo-bill-held'] = 'member-1'
      ..onSoleDecision = ((_, record) => recorded.add(record))
      ..decisionFacts = (_) async => (
        people: [
          (id: 'member-1', name: 'Olga', rights: {'approveExpenses'}),
          if (second) (id: 'member-2', name: 'Marc', rights: {'approveExpenses'}),
        ],
        limitUnits: limit,
        checkerUnits: 0,
        settingsOn: true,
        testSide: false,
        practises: false,
        now: DateTime(2026, 11, 2),
      );
    await expectLater(
      r.releaseHold('ws', obligationId: _held, revision: _claim(r).revision, reason: 'mine', requestId: 's1'),
      throwsA(_code(DkCode.dkx11)),
    );
    expect(_claim(r).state, ObligationState.held);
    limit = 100;
    final released = await r.releaseHold(
      'ws', obligationId: _held, revision: _claim(r).revision, reason: 'small, mine', requestId: 's2');
    expect(released.state, ObligationState.open);
    expect(recorded, isEmpty, reason: 'the business allows it: no decision taken alone');

    // alone, above any amount: done, recorded once however often the request is sent
    limit = 0;
    second = false;
    final again = _repo()
      ..billMaker['demo-bill-held'] = 'member-1'
      ..onSoleDecision = r.onSoleDecision
      ..decisionFacts = r.decisionFacts;
    final revision = _claim(again).revision;
    for (var i = 0; i < 2; i++) {
      await again.releaseHold('ws', obligationId: _held, revision: revision, reason: 'agreed', requestId: 's3');
    }
    expect(recorded.single.what, SoleDecisionKind.holdReleased);
  });

  test('a supplier invoice reference is recorded once per supplier', () async {
    final r = FakePurchaseRepository(workspaceId: 'ws');
    PurchaseBillDraft bill(String ref, {String supplier = 's1'}) => oneLineBill(
      grossCents: 1200,
      supplierId: supplier,
      reference: ref,
    );
    final id = await r.saveDraft('ws', 'd1', bill('INV-7'));
    await expectLater(r.saveDraft('ws', 'd2', bill(' inv-7 ')), throwsA(_code(DkCode.dkx09)));
    expect(await r.saveDraft('ws', 'd3', bill('INV-7', supplier: 's2')), isNot(id));
    expect(await r.saveDraft('ws', 'd4', bill('INV-8')), isNot(id), reason: 'another reference is recorded');
  });

  test('the refusals read in words', () {
    registerMoneyRefusals();
    String? words(String code, [String? details]) =>
        knownRefusalText(en, PostgrestException(message: 'x', code: code, details: details));
    expect(words(DkCode.dkx09), en.refusalSupplierReferenceTaken);
    expect(words(DkCode.dkx10), en.refusalPayableHeld);
    expect(words(DkCode.dkx11), en.refusalPayableRelease);
    expect(words(DkCode.dkx11, '{"problem": "self"}'), en.refusalDecideOwn);
    expect(words(DkCode.dkx11, '{"problem": "self", "who": ["Marc"], "more": 2, "limit": 0}'),
        en.refusalDecideOwnWho('Marc and 2 more people'));
    expect(words(DkCode.dkx11, '{"problem": "self", "who": [], "more": 1}'), en.refusalDecideOwnWho('1 other person'));
    expect(words(DkCode.dkx12, '{"line_no": 2, "problem": "reason"}'), en.refusalReceiptRejectionReason('2'));
    expect(words(DkCode.dkx12, '{"line_no": 1, "problem": "more_than_ordered"}'), en.refusalReceiptQuantities('1'));
    expect(words(DkCode.dkx12, 'not json'), en.refusalReceiptQuantities(''));
    // #4973: a quantity with more than six decimals, a line named twice in one delivery
    expect(words(DkCode.dkx12, '{"line_no": 3, "problem": "scale"}'), en.refusalQuantityDecimals('3'));
    expect(words(DkCode.dkx12, '{"line_no": 1, "problem": "duplicate"}'), en.refusalReceiptLineTwice('1'));
  });

  testWidgets('the held bill offers Release to an approver; a release states why', (tester) async {
    final r = _repo();
    Future<void> pump({required bool canRelease}) => tester.pumpWidget(
      ProviderScope(
        overrides: [purchaseRepositoryProvider.overrideWithValue(r)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: PurchaseClaimsSection(
                workspaceId: 'ws',
                claims: [_claim(r)],
                canPay: true,
                canRelease: canRelease,
              ),
            ),
          ),
        ),
      ),
    );
    await pump(canRelease: false);
    expect(find.byKey(const ValueKey('purchase-claim-release-$_held')), findsNothing);
    await pump(canRelease: true);
    await tester.tap(find.byKey(const ValueKey('purchase-claim-release-$_held')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('release-save')));
    await tester.pumpAndSettle();
    expect(find.text(en.purchasesReleaseReasonNeeded), findsOneWidget);
    expect(_claim(r).state, ObligationState.held, reason: 'nothing was sent');
    await tester.enterText(find.byKey(const ValueKey('release-reason')), 'price agreed by phone');
    await tester.tap(find.byKey(const ValueKey('release-save')));
    await tester.pumpAndSettle();
    expect(_claim(r).state, ObligationState.open);
    expect(_claim(r).hold.releaseReason, 'price agreed by phone');
    expect(find.text(en.purchasesReleaseSaved), findsOneWidget);
  });
}
