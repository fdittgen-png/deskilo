// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bank of the Demo that keeps a fee of a card payout, and whose answers get lost or are refused when a test says so.
import 'dart:async';

import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/expense_category.dart';

import 'spread_bank.dart';

/// The category of the bank's charges, and another one.
const feeCharges = ExpenseCategory(id: 'c1', code: 'bank_charges', label: '', sortOrder: 1, builtIn: true, retired: false);
const feeOther = ExpenseCategory(id: 'c2', code: 'other', label: '', sortOrder: 2, builtIn: true, retired: false);

/// The bank of the Demo with what goes wrong, each once, and the request ids it saw.
class FeeBank extends FakeBankStatementRepository {
  FeeBank({required super.money, required super.today});

  /// The fee is booked and its answer does not come.
  bool loseFee = false;

  /// The fee is booked and its answer comes once this is completed.
  Completer<void>? holdFee;

  /// The movements cannot be read once the fee was booked, until this is taken back.
  bool failReadAfterFee = false;

  /// The fee is taken back and the answer does not come.
  bool loseTakingBack = false;

  /// Thrown instead of booking the fee.
  Exception? refuseFee;

  /// Thrown instead of paying the invoices.
  Exception? refuseInvoices;

  /// The invoices are paid and the answer does not come.
  bool loseInvoices = false;

  final feeRequests = <String>[];
  final invoiceRequests = <String>[];
  final takingBackRequests = <String>[];

  @override
  Future<BankLineStatus?> bookLine(
    String lineId, {
    required String note,
    required String requestId,
    String? categoryId,
    String? vatRateId,
    int? feeCents,
  }) async {
    feeRequests.add(requestId);
    if (refuseFee case final refused?) {
      refuseFee = null;
      throw refused;
    }
    final status = await super.bookLine(
      lineId, note: note, requestId: requestId, categoryId: categoryId, vatRateId: vatRateId, feeCents: feeCents);
    if (holdFee case final answer?) {
      holdFee = null;
      await answer.future;
    }
    if (loseFee) {
      loseFee = false;
      throw TimeoutException('no answer');
    }
    return status;
  }

  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async {
    if (failReadAfterFee && feeRequests.isNotEmpty) throw Exception('not read');
    return super.fetchLines(statementId);
  }

  @override
  Future<BankLineStatus?> unbookLine(
    String lineId, {
    required String reason,
    required String requestId,
    String? entryId,
  }) async {
    takingBackRequests.add(requestId);
    final status = await super.unbookLine(lineId, reason: reason, requestId: requestId, entryId: entryId);
    if (loseTakingBack) {
      loseTakingBack = false;
      throw TimeoutException('no answer');
    }
    return status;
  }

  @override
  Future<BankLineStatus?> allocateLine(
    String lineId, {
    required List<BankSplitPart> parts,
    required String note,
    required String requestId,
  }) async {
    invoiceRequests.add(requestId);
    if (refuseInvoices case final refused?) {
      refuseInvoices = null;
      throw refused;
    }
    final status = await super.allocateLine(lineId, parts: parts, note: note, requestId: requestId);
    if (loseInvoices) {
      loseInvoices = false;
      throw TimeoutException('no answer');
    }
    return status;
  }
}

/// The page of a card payout of 245.00 on a [FeeBank].
class FeePage extends SpreadBank {
  FeePage(super.tester) : super(makeBank: _feeBank);

  static FeeBank _feeBank(DemoMoney money, DateTime today) => FeeBank(money: money, today: today);

  /// The bank with what goes wrong.
  FeeBank get fees => bank as FeeBank;

  /// Opens the movement and chooses the invoices [numbers], one after the other.
  Future<void> choose(List<String> numbers) async {
    await openLine();
    for (final (i, number) in numbers.indexed) {
      if (i > 0) await press('bank-review-add');
      await press('bank-match-invoice-id-$number');
    }
  }

  /// The fees that stand on the movement, in cents; empty when there is none.
  Future<String> booked() async => [
    for (final e in (await line()).booked.entries)
      if (e.kind == BankEntryKind.fee) '${e.amountCents}',
  ].join(' ');
}
