// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business whose bank paid Agence Numa 793.43 for a bill nobody recorded yet: Olga works in it, Marc may join her. The
// Demo's bank and purchases answer by the server's rules.
import 'dart:async';

import 'package:deskilo/core/demo/data/bank_line_ends.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../purchase_bill_form_kit.dart';

const _rights = {'approveExpenses', 'recordOutgoingPayments', 'issueInvoices', 'managePurchases', 'manageBilling'};

/// The purchases, with every approval counted; the first answer is lost when [loseApproval] says so.
class PaidBillPurchases extends FakePurchaseRepository {
  PaidBillPurchases() : super(workspaceId: 'ws');

  int approvals = 0;
  bool loseApproval = false;

  /// Somebody else changes the bill right after it was sent for approval.
  bool changeOnceSent = false;

  /// Somebody else changes the tax of the bill right after the form saved it.
  bool changeOnceSaved = false;

  /// The first sending for approval does not reach the server.
  bool refuseSending = false;

  @override
  Future<String> saveDraft(String workspaceId, String requestId, PurchaseDraft draft) async {
    final id = await super.saveDraft(workspaceId, requestId, draft);
    if (changeOnceSaved) {
      changeOnceSaved = false;
      await changeTax();
    }
    return id;
  }

  @override
  Future<PurchaseState> submitBill(String workspaceId, String purchaseId, int revision, String requestId) async {
    if (refuseSending) {
      refuseSending = false;
      throw TimeoutException('not sent');
    }
    final state = await super.submitBill(workspaceId, purchaseId, revision, requestId);
    if (changeOnceSent) {
      changeOnceSent = false;
      changeSupplier();
    }
    return state;
  }

  /// Somebody else saves the only bill with another tax on its line; the supplier, the total, the number and the date stay.
  Future<void> changeTax() {
    final d = held.single;
    return super.saveDraft(
      'ws',
      'other-tax',
      oneLineBill(
        grossCents: d.summary.grossCents,
        taxCents: 0,
        purchaseId: d.summary.id,
        expectedRevision: d.revision,
        supplierId: d.summary.supplierId,
        reference: d.summary.reference,
        originalDate: d.summary.originalDate,
        dueOn: d.dueOn,
      ),
    );
  }

  /// Somebody else puts another supplier on the only bill; its total, its number and its date stay.
  void changeSupplier() {
    final d = held.single;
    held[0] = PurchaseDetail(
      summary: PurchaseSummary(
        id: d.summary.id,
        kind: d.summary.kind,
        state: d.summary.state,
        category: d.summary.category,
        reference: d.summary.reference,
        currency: d.summary.currency,
        grossCents: d.summary.grossCents,
        originalDate: d.summary.originalDate,
        supplierId: 's-2',
      ),
      revision: d.revision + 1,
      lines: d.lines,
      sources: d.sources,
      supplierName: 'Studio Nord',
      dueOn: d.dueOn,
    );
  }

  @override
  Future<PurchaseState> decideBill(
    String workspaceId,
    String purchaseId,
    int revision, {
    required bool approve,
    required String reason,
    required String requestId,
  }) async {
    final state = await super.decideBill(workspaceId, purchaseId, revision, approve: approve, reason: reason, requestId: requestId);
    approvals++;
    if (loseApproval) {
      loseApproval = false;
      throw TimeoutException('no answer');
    }
    return state;
  }
}

/// The bank, whose first match is refused when [refuseMatch] says so.
class PaidBillBank extends FakeBankStatementRepository {
  PaidBillBank() : super(money: DemoMoney(), today: DateTime.utc(2026, 11, 5));

  bool refuseMatch = false;

  @override
  Future<BankLineStatus?> payBill(String lineId, {required BillCandidate bill, required String requestId}) async {
    if (refuseMatch) {
      refuseMatch = false;
      throw StateError('not now');
    }
    return super.payBill(lineId, bill: bill, requestId: requestId);
  }
}

/// Olga's business with its one movement.
class PaidBillBusiness {
  PaidBillBusiness({List<String> others = const [], this.currency = 'EUR'}) {
    purchases.decisionFacts = (_) async => (
      people: [
        (id: 'member-1', name: 'Olga', rights: _rights),
        for (final name in others) (id: 'other-$name', name: name, rights: _rights),
      ],
      limitUnits: 0,
      checkerUnits: 0,
      settingsOn: true,
      testSide: false,
      practises: false,
      now: DateTime.utc(2026, 11, 2, 9),
    );
    final bills = DemoPurchaseBankBills(purchases, 'ws');
    bank
      ..bills = bills
      ..billOfLine = bills.billOfLine;
  }

  /// The currency of the account; the business's own is the euro.
  final String currency;
  final purchases = PaidBillPurchases();
  final bank = PaidBillBank();

  /// The movement as the bank has it now.
  Future<StoredBankLine> line() async => (await bank.fetchLines((await bank.fetchStatements('ws')).single.id)).single;

  /// The bank's file with the one movement comes in.
  Future<void> importMovement() => bank.importStatement(
    'ws',
    statement: BankStatement(
      format: BankFileFormat.camt054,
      account: 'FR7630006000011234567890189',
      currency: currency,
      lines: [
        BankLine(
          position: 1, bookingDate: DateTime.utc(2026, 11, 3), valueDate: DateTime.utc(2026, 11, 3), amountCents: -79343,
          currency: currency, transactionId: 'T1', counterpartyName: 'AGENCE NUMA', remittance: 'Website',
        ),
      ],
    ),
    sourceSha256: 'f' * 64,
    fileName: 'paid.xml',
  );

  /// Opens the statement in a window of [size] with text at [scale]. [approves]: Olga may approve bills.
  Future<void> open(WidgetTester tester, {Size size = const Size(1440, 1200), double scale = 1, bool approves = true}) async {
    await importMovement();
    final statement = (await bank.fetchStatements('ws')).single;
    await pumpBill(
      tester,
      BankLinesView(
        workspaceId: 'ws', statement: statement, canMatch: true, canReconcile: true, canRecordBill: true,
        panes: size.width > 1000, onClose: () {},
      ),
      purchases: purchases,
      size: size,
      scale: scale,
      overrides: [
        bankStatementRepositoryProvider.overrideWithValue(bank),
        invoicesProvider.overrideWith((ref) async => const []),
        invoiceMatchesProvider.overrideWith((ref) async => const {}),
        purchaseApprovalAccessProvider.overrideWith((ref, id) => approves),
        purchaseDecisionReadsProvider.overrideWithValue(purchases),
      ],
    );
    await tester.pumpAndSettle();
  }

  /// Clicks the movement.
  Future<void> openLine(WidgetTester tester) async => tapBill(tester, 'bank-line-tile-${(await line()).id}');
}
