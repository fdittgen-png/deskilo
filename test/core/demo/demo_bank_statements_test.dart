// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank of the Demo shows what a person confirms and checks: three sure matches, and a statement that does not follow
// the one before it.
import 'package:deskilo/core/demo/data/bank_statement_demo_seed.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement_check.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('three payments are sure: two by their reference, one by the number of the invoice in its text', () async {
    final money = DemoFixture.build().money;
    final bank = seedDemoBankStatements(money, DateTime.utc(2026, 7, 14));
    final statement = (await bank.fetchStatements('ws-1')).singleWhere((s) => s.statementRef == 'DEMO-NTFCTN-1');
    final open = openInvoices(money.invoices, money.invoiceMatchesStore);
    final sure = BankWorkList(await bank.fetchLines(statement.id), open, windowDays: 60).sureBatch;
    expect(sure, hasLength(3));
    final named = sure.singleWhere((s) => s.line.reference.isEmpty);
    expect(named.line.remittance, contains(named.sureMatch!.invoice.number));
    expect(named.line.amountCents, named.sureMatch!.invoice.dueCents);
  });

  test('the second statement of an account opens with 50.00 less than the first closed with, and adds up by itself', () async {
    final bank = seedDemoBankStatements(DemoFixture.build().money, DateTime.utc(2026, 7, 14));
    final all = await bank.fetchStatements('ws-1');
    final later = all.singleWhere((s) => s.statementRef == 'DEMO-REPORT-202603');
    final check = BankStatementCheck.of(later, await bank.fetchLines(later.id), all);
    expect((check.continuity, check.missingCents), (BankContinuity.missing, 5000));
    expect(check.differenceCents, 0);
    final first = all.singleWhere((s) => s.statementRef == 'DEMO-REPORT-202601');
    expect(BankStatementCheck.of(first, await bank.fetchLines(first.id), all).continuity, BankContinuity.first);
  });
}
