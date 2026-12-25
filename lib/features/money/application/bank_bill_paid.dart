// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bill that is right and paid by one bank movement: sent for approval, approved and matched, one released command
// after the other.
import 'package:meta/meta.dart';

import '../../../core/ids/request_id.dart';
import '../domain/bank/bank_records.dart';
import '../domain/purchase.dart';
import 'bank_import_commands.dart';
import 'purchase_commands.dart';

/// Why the steps ended before the match although nothing failed: somebody else approves the bill, its goods are not
/// settled, it is not over what is left of the movement or in another currency, or it is not the bill the person saw.
enum BillPaidStop { waits, held, otherAmount, otherCurrency, changed }

/// A supplier's bill as the person had it before them when they said that it is right.
@immutable
class BillAsSeen {
  const BillAsSeen._({
    required this.purchaseId,
    required this.revision,
    required this.supplierId,
    required this.grossCents,
    required this.currency,
    required this.reference,
    required this.date,
  });

  /// The bill as a page showed it.
  factory BillAsSeen.read(PurchaseDetail bill) => BillAsSeen._(
    purchaseId: bill.summary.id,
    revision: bill.revision,
    supplierId: bill.summary.supplierId,
    grossCents: bill.summary.grossCents,
    currency: bill.summary.currency,
    reference: bill.summary.reference,
    date: bill.summary.originalDate,
  );

  /// The bill the person typed, just saved as [purchaseId].
  factory BillAsSeen.entered(String purchaseId, PurchaseBillDraft draft) => BillAsSeen._(
    purchaseId: purchaseId,
    revision: null,
    supplierId: draft.supplierId,
    grossCents: draft.lines.fold(0, (sum, l) => sum + l.grossCents),
    currency: draft.currency ?? '',
    reference: draft.reference,
    date: draft.originalDate,
  );

  final String purchaseId;

  /// Null for a bill just typed: its save answers with the id alone.
  final int? revision;
  final String? supplierId;
  final int grossCents;

  /// Empty for the business's own.
  final String currency;
  final String reference;
  final DateTime? date;

  /// Whether [bill] is still this one, in a business whose own currency is [ownCurrency]. Neither the sending nor the
  /// approval of a bill changes its revision, so a bill our own steps moved on is still the same.
  bool isStill(PurchaseDetail bill, {required String ownCurrency}) {
    final now = BillAsSeen.read(bill);
    return (revision == null || revision == now.revision) &&
        supplierId == now.supplierId &&
        grossCents == now.grossCents &&
        currencyOr(ownCurrency) == now.currencyOr(ownCurrency) &&
        reference.trim() == now.reference.trim() &&
        _sameDay(date, now.date);
  }

  /// The currency of the bill, [own] when it names none.
  String currencyOr(String own) => (currency.isEmpty ? own : currency).toUpperCase();

  /// Whether [a] and [b] are the same day of the calendar, or both unknown.
  static bool _sameDay(DateTime? a, DateTime? b) => a?.year == b?.year && a?.month == b?.month && a?.day == b?.day;
}

/// The three steps of one bill and one movement. Each step starts from what the server says now, so a repeat goes on where
/// the last one ended, and a step whose answer was lost is sent again under its own request id.
class BankBillPaid {
  BankBillPaid({
    required this.workspaceId,
    required this.purchaseId,
    required this.purchases,
    required this.decisions,
    required this.bank,
    required this.readBill,
    required this.readLine,
  });

  final String workspaceId;
  final String purchaseId;
  final PurchaseCommands purchases;
  final PurchaseDecisionReads decisions;
  final BankImportCommands bank;

  /// The bill as the server has it now.
  final Future<PurchaseDetail> Function() readBill;

  /// The movement as the server has it now; null when it is not on the statement any more.
  final Future<StoredBankLine?> Function() readLine;

  /// One id per step and revision: the same step sent again is done once.
  final _ids = <String, String>{};

  /// Whether the bill is approved, as far as an answer said so.
  bool approved = false;

  /// Whether the match was sent: only then a movement that is closed was closed by it.
  bool _matchSent = false;

  /// Why the last run ended early; null when it did not, or failed.
  BillPaidStop? stop;

  /// Who approves the bill instead, after [BillPaidStop.waits].
  DecisionWaits waits = noDecisionWaits;

  String _id(String step) => _ids.putIfAbsent(step, newRequestId);

  /// Does what is left to do for the bill as the person saw it, [seen], and the movement [line], in a business whose own
  /// currency is [ownCurrency]. Answers where the movement stands, or null when it was not matched: [stop] says why. A
  /// refusal propagates.
  Future<BankLineStatus?> run(BillAsSeen seen, {required StoredBankLine line, required String ownCurrency}) async {
    stop = null;
    var bill = await readBill();
    if (!seen.isStill(bill, ownCurrency: ownCurrency)) return _stopped(BillPaidStop.changed);
    // from here on the bill just typed is held to its revision too
    final right = BillAsSeen.read(bill);
    if (right.currencyOr(ownCurrency) != line.currency.toUpperCase()) return _stopped(BillPaidStop.otherCurrency);
    if (bill.summary.state != PurchaseState.approved && right.grossCents != line.leftCents) return _stopped(BillPaidStop.otherAmount);
    if (bill.summary.state == PurchaseState.draft) {
      await purchases.submit(workspaceId, bill, _id('submit:${bill.revision}'));
      bill = await readBill();
      if (!right.isStill(bill, ownCurrency: ownCurrency)) return _stopped(BillPaidStop.changed);
    }
    if (bill.summary.state == PurchaseState.pending) {
      final may = await decisions.decision(workspaceId, purchaseId);
      if (!may.canApprove) return _waitsFor(may.waits);
      await purchases.decide(workspaceId, bill, approve: true, reason: '', requestId: _id('approve:${bill.revision}'));
      bill = await readBill();
      // a bill that needs a second approval still waits
      if (bill.summary.state == PurchaseState.pending) return _waitsFor((await decisions.decision(workspaceId, purchaseId)).waits);
    }
    approved = bill.summary.state == PurchaseState.approved;
    return approved ? _match(bill) : null;
  }

  /// Pays the approved [bill] with the movement as it is now.
  Future<BankLineStatus?> _match(PurchaseDetail bill) async {
    final line = await readLine();
    if (line == null || line.status != BankLineStatus.open) return _matchSent ? line?.status : null;
    final owed = bill.obligations.where((o) => o.creditorKind == CreditorKind.supplier).firstOrNull;
    if (owed == null || !owed.payable) return _stopped(BillPaidStop.held);
    if (owed.remainingCents != line.leftCents) return _stopped(BillPaidStop.otherAmount);
    _matchSent = true;
    return bank.payBill(
      line,
      bill: BillCandidate(
        obligationId: owed.id,
        revision: owed.revision,
        supplier: owed.creditorName ?? '',
        reference: bill.summary.reference,
        amountCents: owed.amountCents,
        remainingCents: owed.remainingCents,
      ),
      requestId: _id('match:${owed.revision}'),
    );
  }

  /// Where the movement stands when the match reached the server although its answer did not come; null when it did not.
  Future<BankLineStatus?> matchedStatus() async {
    if (!_matchSent) return null;
    final line = await readLine();
    return line == null || line.status == BankLineStatus.open ? null : line.status;
  }

  /// Ends the run for [why].
  BankLineStatus? _stopped(BillPaidStop why) {
    stop = why;
    return null;
  }

  /// Ends the run because the bill waits for [people].
  BankLineStatus? _waitsFor(DecisionWaits people) {
    waits = people;
    return _stopped(BillPaidStop.waits);
  }
}
