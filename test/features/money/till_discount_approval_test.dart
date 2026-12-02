// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4575 -- a discount refused beyond the business's limit is put to a supervisor at the till: the basket offers to ask,
// the cashier picks someone who holds the right, a wrong PIN is refused in words and the line keeps its price, the right
// PIN approves it and the line says who did; a sale that changed meanwhile is asked again, too many wrong PINs lock the
// supervisor's approvals, a business with nobody to ask says so, and a cashier who holds the right gives the discount
// without asking anyone. On the Demo till (the server's rules, 1055), at 390, 1024 and 1440.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_parts.dart';
import 'package:deskilo/features/money/domain/till_discount_approval.dart';
import 'package:deskilo/features/money/domain/till_line.dart';
import 'package:deskilo/features/money/presentation/till_basket.dart';
import 'package:deskilo/features/money/presentation/till_discount_approval_dialog.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:deskilo/features/money/presentation/till_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _sam = TillApprover(memberId: 'm-sam', name: 'Sam Supervisor');
const _olive = TillApprover(memberId: 'm-olive', name: 'Olive Owner');

DemoTill _till({bool may = false, bool nobody = false}) => DemoTill(
  country: 'FR',
  currency: 'EUR',
  vatPercent: 20,
  pricing: DemoTillPricing(
    mayApproveDiscounts: may,
    approvers: nobody
        ? const []
        : const [(who: _sam, pin: '4821'), (who: _olive, pin: '1357')],
  ),
);

/// Oat milk at 2.10, asked 15 % off: beyond the Demo's limit of 10 %.
Future<TillSession> _refused(DemoTill till) async {
  final s = TillSession(port: till, workspaceId: 'ws');
  await s.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l');
  await s.setPricing(0, discount: '15');
  return s;
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The basket of [session], whose "ask a supervisor" opens the dialog as the till screen does.
Future<void> _pump(
  WidgetTester tester,
  TillSession session,
  DemoTill till,
  Size size,
) async {
  await pumpApp(
    tester,
    size: size,
    Scaffold(
      body: ValueListenableBuilder<TillState>(
        valueListenable: session.state,
        builder: (context, state, _) => TillBasket(
          state: state,
          onQuantity: (_) {},
          onRemove: (_) {},
          onPay: () {},
          onNext: () {},
          onRetry: () {},
          onConfirm: () {},
          onAskApproval: () => unawaited(
            showTillDiscountApproval(
              context,
              session: session,
              approvals: till,
              index: 0,
            ),
          ),
        ),
      ),
    ),
    overrides: standardTestOverrides(),
  );
  await _settle(tester);
}

/// [_refused] on the screen, driven in the test's own time as the till screen drives it.
Future<TillSession> _refusedOn(
  WidgetTester tester,
  DemoTill till,
  Size size,
) async {
  final s = TillSession(port: till, workspaceId: 'ws');
  await _pump(tester, s, till, size);
  unawaited(s.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l'));
  await _settle(tester);
  unawaited(s.setPricing(0, discount: '15'));
  await _settle(tester);
  return s;
}

Future<void> _ask(
  WidgetTester tester, {
  required TillApprover who,
  required String pin,
}) async {
  await tester.tap(
    find.byKey(ValueKey('till-discount-approver-${who.memberId}')),
  );
  await tester.pump();
  await tester.enterText(find.byKey(const ValueKey('till-discount-pin')), pin);
  await tester.tap(find.byKey(const ValueKey('till-discount-approve')));
  await _settle(tester);
}

void main() {
  test('the approval rides on the line, and any other pricing of it drops the approval', () async {
    final s = await _refused(_till());
    expect(
      tillProblemText(_en, s.state.value.problem!),
      _en.tillDiscountBeyond,
    );
    final line = s.state.value.lines.single.withPricing(
      discount: '15',
      discountApproval: 'a-1',
      discountApprovedBy: 'Sam',
    );
    expect(line.toJson()['discount_approval_id'], 'a-1');
    expect(line.withQuantity('2').discountApproval, 'a-1');
    expect(
      line.withPricing(discount: '20').discountApproval,
      isNull,
      reason: 'a new discount is asked again',
    );
    expect(
      line.withPricing(price: '1', reason: 'x').discountApprovedBy,
      isNull,
    );
  });

  test('a sale that changed meanwhile is asked again, and too many wrong PINs lock the supervisor', () async {
    final till = _till();
    final s = TillSession(port: till, workspaceId: 'ws');
    await s.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l');
    final first = s.state.value.draft!;
    await s.setPricing(0, discount: '15');
    // the same sale priced meanwhile from elsewhere: the till's revision is behind
    await till.draft(
      'ws',
      requestId: 'elsewhere',
      lines: const [
        TillLine(
          itemId: 'demo-item-milk',
          name: 'Oat milk',
          quantity: '2',
          unit: 'l',
        ),
      ],
      receiptId: first.receiptId,
      expectedRevision: first.revision,
    );
    final stale = await approveTillDiscount(
      s,
      till,
      0,
      approver: _sam,
      pin: '4821',
    ).then<Object?>((r) => r, onError: (Object e) => e);
    expect(
      stale,
      isNot(isA<TillApprovalRefusal>()),
      reason: 'the sale moved on: the server refuses, it does not answer',
    );
    expect(tillProblemText(_en, stale!), _en.refusalCounterChanged);

    final again = await _refused(_till());
    final t = again.port as DemoTill;
    for (var i = 0; i < 5; i++) {
      expect(
        await approveTillDiscount(again, t, 0, approver: _olive, pin: '0000'),
        TillApprovalRefusal.wrongPin,
      );
    }
    expect(
      await approveTillDiscount(again, t, 0, approver: _olive, pin: '1357'),
      TillApprovalRefusal.locked,
    );
    expect(
      await approveTillDiscount(again, t, 0, approver: _sam, pin: '4821'),
      isNull,
      reason: 'another supervisor is not locked',
    );
  });

  test(
    'a cashier who holds the right gives the discount without asking anyone',
    () async {
      final s = await _refused(_till(may: true));
      expect(s.state.value.problem, isNull);
      expect(
        s.state.value.draft!.totals.grossMinor,
        179,
        reason: '2.10 less 15 %',
      );
    },
  );

  for (final size in const [Size(390, 844), Size(1024, 768), Size(1440, 900)]) {
    testWidgets(
      'at ${size.width.toInt()}: a wrong PIN is refused in words, the right one approves and the line names who',
      (tester) async {
        final till = _till();
        final s = await _refusedOn(tester, till, size);
        expect(find.text(_en.tillDiscountBeyond), findsOneWidget);
        await tester.ensureVisible(
          find.byKey(const ValueKey('till-discount-ask')),
        );
        await tester.tap(find.byKey(const ValueKey('till-discount-ask')));
        await _settle(tester);
        expect(
          find.byKey(const ValueKey('till-discount-approval')),
          findsOneWidget,
        );
        expect(find.text(_sam.name), findsOneWidget);

        await _ask(tester, who: _sam, pin: '0000');
        expect(find.text(_en.tillDiscountApproveWrongPin), findsOneWidget);
        expect(
          s.state.value.draft,
          isNull,
          reason: 'the line keeps its price: nothing is priced at 15 %',
        );

        await _ask(tester, who: _sam, pin: '4821');
        expect(
          find.byKey(const ValueKey('till-discount-approval')),
          findsNothing,
          reason: 'approved, the dialog closes',
        );
        expect(s.state.value.draft!.totals.grossMinor, 179);
        expect(
          find.textContaining(_en.tillDiscountApprovedBy(_sam.name)),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('till-discount-ask')), findsNothing);
      },
    );

    testWidgets(
      'at ${size.width.toInt()}: a business with nobody to ask says so',
      (tester) async {
        await _refusedOn(tester, _till(nobody: true), size);
        await tester.ensureVisible(
          find.byKey(const ValueKey('till-discount-ask')),
        );
        await tester.tap(find.byKey(const ValueKey('till-discount-ask')));
        await _settle(tester);
        expect(find.text(_en.tillDiscountApproveNobody), findsOneWidget);
      },
    );
  }
}
