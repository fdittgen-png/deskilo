// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person has to pay for a month is one amount on the member's page, on the phone, at the desk and on paper: what
// the month's documents still ask, and what of the month no document holds.
import 'package:deskilo/features/members/presentation/widgets/member_money_card.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/money_faces.dart';

/// The month's subscription invoice of 120.00.
final _subscription = Invoice(
  id: 's',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'U-s',
  issuedAt: kTestNow,
  title: kTestPeriod,
  period: kTestPeriod,
  kind: InvoiceKind.subscription,
  lines: const [InvoiceLine(kind: 'subscription', label: '100', amountCents: 12000)],
  totalCents: 12000,
  currency: 'EUR',
  memberName: 'Chiara Rossi',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
);

/// A payment of [paid] matched to [_subscription].
InvoiceMatch _match(int paid, String resolution) =>
    InvoiceMatch(invoiceId: 's', paidCents: paid, resolution: resolution, matchedAt: kTestNow);

/// The books of a month with a fee of 120.00 and, where [used] is not 0, something used after the invoice.
DemoMoney _books({int used = 0}) {
  final money = DemoMoney();
  money.statements[kTestPeriod] = Statement(
    period: kTestPeriod,
    subscriptionPct: 100,
    feeCents: 12000,
    includedHalfDays: 18,
    openDays: 21,
    usedHalfDays: 9,
    extraHalfDays: 0,
    overageCents: 0,
    creditsCents: -used,
    balanceCents: -12000 - used,
  );
  if (used != 0) {
    money.ledger.add(LedgerEntry(
      id: 'coffee',
      memberId: 'member-1',
      kind: LedgerKind.charge,
      category: LedgerCategory.service,
      amountCents: used,
      description: 'Coffee',
      period: kTestPeriod,
      createdAt: kTestNow.add(const Duration(hours: 1)),
    ));
  }
  return money;
}

/// The member's page over [money].
Future<void> _pumpMember(WidgetTester tester, DemoMoney money) async {
  await pumpApp(
    tester,
    const Scaffold(body: SingleChildScrollView(child: MemberMoneyCard(memberId: 'member-1', isSelf: false))),
    overrides: standardTestOverrides(money: money),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('a paid invoice of 120.00 and 2.00 used since', () {
    DemoMoney books() => _books(used: 200)
      ..invoices.add(_subscription)
      ..invoiceMatchesStore['s'] = _match(12000, 'exact');

    testWidgets("the member's page asks for 2.00", (tester) async {
      await _pumpMember(tester, books());
      expect(tester.widget<Text>(find.byKey(const ValueKey('member-month-balance'))).data, contains('€2.00'));
    });

    testWidgets('the bill on the phone asks for 2.00', (tester) async {
      await pumpFaces(tester, money: books());
      expect(
        find.descendant(of: find.byKey(const ValueKey('money-month-balance')), matching: find.textContaining('2.00')),
        findsOneWidget,
      );
    });
  });
}
