// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 / #5136 -- what a person decides for one movement, asked in the
// dialog or task its state calls for, and the write it comes to: a review;
// money in matched to an invoice or (L3) taken as a customer's payment with
// no invoice yet; a customer's payment assigned in Invoices, matched here or
// taken back; money out reconciled with a payment reported as made or (L5)
// paying an open bill; money in the arrival of a provider's payout (L6); any
// movement set aside (L8); BK1 money in attached to a payment a customer
// declared (#5213) and money out the refund paid on a credit note (#5204); and
// each undone with a reason, a bill's payment reversed with it when the person
// says so; #5285 the two sides of a transfer between own accounts paired,
// proposed first; #5286 money in that brought back a payment out, proposed
// first when the bank says so. One request id per decision: a
// retry of the send never acts on a later decision of the same movement.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/list_detail_route.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../application/bank_bill_paid.dart' show BillAsSeen;
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart' show BankLineKind;
import '../bank_labels.dart' show bankPayerName;
import 'bank_allocations_dialog.dart';
import 'bank_entry_undo.dart' show BankEntryUndoing;
import 'bank_line_close_dialogs.dart';
import 'bank_line_dialogs.dart';
import 'bank_line_ends.dart';
import 'bank_line_entries.dart';
import 'bank_line_return_dialog.dart';
import 'bank_out_expected.dart' show recordExpectedBill;
import 'bank_out_review.dart';
import 'bank_own_money.dart' show opensAgainFromPrivate;
import 'bank_payer_dialog.dart';
import 'bank_recorded_dialog.dart';
import 'bank_recorded_payments_page.dart';
import 'bank_review_sending.dart';
import 'bank_split_review.dart';
import 'bank_split_review_parts.dart' show BankOtherEnd;
import 'bank_spread_parts.dart' show bankPartName;
import 'bank_supplier_refund_dialog.dart';
import 'bank_till_cards_page.dart';
import 'bank_till_deposit_dialog.dart';
import 'purchase_dialogs.dart' show showPurchaseBillDialog;
import 'recurring_cost_form.dart';

/// What a decision on a line reads: the [item], the [commands] that write it,
/// [page] what the review of money in needs of the page,
/// [proposed] the invoice chosen beside it at the desk, [names] the members'
/// names for a payment that names none, and #5201 [bills] the space and
/// whether the person records supplier bills.
class BankLineAsk {
  const BankLineAsk({
    required this.commands,
    required this.item,
    required this.page,
    this.proposed,
    this.names = const {},
    this.bills,
    this.canMatch = true,
    this.credit,
    this.deposit,
    this.cards = false,
    this.recorded = false,
    this.ends = false,
    this.recurring,
    this.before,
  });

  final BankImportCommands commands;
  final BankWorkItem item;
  final BankReviewPage page;
  final String? proposed;
  final Map<String, String> names;
  final ({String workspaceId, bool canRecordBill})? bills;

  /// The person may match money in to customers' invoices.
  final bool canMatch;

  /// The supplier's credit chosen beside the movement at the desk: matched at once.
  final SupplierRefund? credit;

  /// The cash of a till chosen there: matched at once.
  final TillDeposit? deposit;
  /// The card sales of the tills were chosen there.
  final bool cards;

  /// The payments recorded by hand that the movement pays out were chosen there.
  final bool recorded;

  /// Beside the movement at the desk the person said that it is no invoice: the review is left out.
  final bool ends;

  /// The way to a new recurring cost; null when the person may not enter one.
  final RecurringCostFlow? recurring;

  /// What an equal movement ended as last time; null when nothing is offered.
  final BankEndBefore? before;

  StoredBankLine get line => item.line;

  /// What the undoing of an entry of the movement needs.
  BankEntryUndoing get undoing => (commands: commands, page: page);

  /// The same question about [now], the movement as it was read again.
  BankLineAsk about(BankWorkItem now) => BankLineAsk(
    commands: commands,
    item: now,
    page: page,
    names: names,
    bills: bills,
    canMatch: canMatch,
    recurring: recurring,
    before: before,
  );
}

/// The write the person decided for the line of [ask], or null when they
/// decided nothing (or went to Invoices).
Future<Future<void> Function()?> askBankLineDecision(BuildContext context, BankLineAsk ask) async {
  final line = ask.line;
  if (ask.before?.pressed ?? false) return _askEnds(context, ask);
  final elsewhere = ask.proposed != null || ask.credit != null || ask.deposit != null || ask.ends;
  if (await _askedInBooks(context, ask, elsewhere: elsewhere) || !context.mounted) return null;
  if (!await _goesOnFromEntries(context, ask) || !context.mounted) return null;
  final refund = await _askSupplierRefund(context, ask);
  if (refund.decided || !context.mounted) return refund.write;
  final till = await askBankTillDeposit(context, line, commands: ask.commands.tillDeposits, chosen: ask.deposit, shownBeside: ask.page.listBeside && ask.canMatch);
  if (till.decided || !context.mounted) return till.write;
  if (line.tillMoney.carries) return _askEnds(context, ask);
  final proposed = await _askProposals(context, ask);
  if (proposed.decided || !context.mounted) return proposed.write;
  if (ask.ends) return _askEnds(context, ask);
  // An invoice chosen beside the movement at the desk is matched at once.
  if (_showsAllocations(line) && ask.proposed == null) return _askAllocated(context, ask);
  return _askByStatus(context, ask);
}

/// The pages of money that is in the books already, each opened where it comes first: the card sales of the tills, then the
/// payments recorded by hand that a payment service pays out. Answers whether the movement was dealt with there.
Future<bool> _askedInBooks(BuildContext context, BankLineAsk ask, {required bool elsewhere}) async {
  final commands = ask.commands.tillDeposits;
  final cards = await askedBankTillCards(
    context,
    ask.line,
    commands: commands.cards,
    page: ask.page,
    person: (canMatch: ask.canMatch, wanted: ask.cards, elsewhere: elsewhere || ask.recorded),
  );
  if (cards || !context.mounted) return true;
  return askedBankRecordedPayments(
    context,
    ask.item,
    commands: commands.recorded,
    page: ask.page,
    person: (canMatch: ask.canMatch, wanted: ask.recorded, elsewhere: elsewhere || ask.cards),
  );
}

/// Whether the decision goes on: what was booked from the movement is seen first, and undone there. Where it paid
/// invoices too, their breakdown shows both.
Future<bool> _goesOnFromEntries(BuildContext context, BankLineAsk ask) async =>
    ask.line.booked.entries.isEmpty ||
    ask.proposed != null ||
    _showsAllocations(ask.line) ||
    await showBankLineEntries(context, line: ask.line, undoing: ask.undoing);

/// What is decided for the line of [ask] where it stands, once nothing else was proposed or shown for it.
Future<Future<void> Function()?> _askByStatus(BuildContext context, BankLineAsk ask) async {
  final line = ask.line;
  switch (line.status) {
    case BankLineStatus.review:
      final duplicate = await showBankReviewDialog(context);
      if (duplicate == null) return null;
      return () => ask.commands.review(line, duplicate: duplicate);
    // BK1 (#5213) -- a line attached to a declared payment is detached, whatever the payment settled.
    case BankLineStatus.recorded || BankLineStatus.matched when line.isMoneyIn && line.declaredPayment != null:
      return _undoIn(context, ask, takeBack: false);
    case BankLineStatus.recorded when line.isCustomerPayment:
      return _askRecorded(context, ask);
    case BankLineStatus.open || BankLineStatus.recorded when line.isMoneyIn:
      return _match(context, ask, offerPayment: line.status == BankLineStatus.open);
    case BankLineStatus.open:
      return _askOut(context, ask);
    case BankLineStatus.reconciled:
      return _askUndoOut(context, ask.commands, line);
    case BankLineStatus.payout || BankLineStatus.setAside:
      return _askReopen(context, ask);
    case BankLineStatus.matched when line.isMoneyIn:
      return _undoIn(context, ask, takeBack: false);
    case BankLineStatus.duplicate || BankLineStatus.recorded || BankLineStatus.pending || BankLineStatus.matched:
      return null;
  }
}

/// Whether opening [line] shows where its money went first: money in that paid an invoice, once the server says its
/// parts. From there a payment still partly free goes on to the match.
bool _showsAllocations(StoredBankLine line) =>
    line.isMoneyIn &&
    line.allocations.isNotEmpty &&
    (line.status == BankLineStatus.matched ||
        line.status == BankLineStatus.pending ||
        line.status == BankLineStatus.recorded);

/// Where the money of the line of [ask] went, then what the person chose: an invoice opened over the statement, an
/// undo, which asks its reason, or the match of what is still free.
Future<Future<void> Function()?> _askAllocated(BuildContext context, BankLineAsk ask) async {
  final canUndo = ask.line.status != BankLineStatus.pending;
  final next = await showBankAllocationsDialog(context, ask.line, canUndo: canUndo, undoing: ask.undoing);
  if (next == null || !context.mounted) return null;
  switch (next) {
    case (step: BankAllocationsStep.openInvoice, invoiceId: final id?):
      openRecordOver(context, Routes.invoice(id));
      return null;
    case (step: BankAllocationsStep.undoPart, invoiceId: final id?):
      return _undoPart(context, ask, id);
    case (step: BankAllocationsStep.matchRest, invoiceId: _):
      return _match(context, ask, offerPayment: false);
    case (step: _, invoiceId: _):
      return _undoIn(context, ask, takeBack: false);
  }
}

/// What the line of [ask] paid on [invoiceId] undone alone, once the person said why.
Future<Future<void> Function()?> _undoPart(BuildContext context, BankLineAsk ask, String invoiceId) async {
  final line = ask.line;
  final parts = line.allocations.where((a) => a.invoiceId == invoiceId);
  final cents = parts.fold(0, (sum, a) => sum + a.amountCents);
  final undo = await showBankUndoDialog(
    context,
    ask: BankUndoAsk(
      ofMatch: true,
      ofSpread: line.isSpread,
      part: (number: line.isSpread ? bankPartName(parts.first.customer, parts.first.number) : parts.first.number, amount: appFormatOf(context).moneyIn(line.currency).formatMinor(cents)),
    ),
  );
  if (undo == null) return null;
  return () => ask.commands.unallocate(line, invoiceId: invoiceId, reason: undo.reason);
}

/// What the proposals of a line decided: [decided] when the person confirmed one ([write]) or cancelled; not when
/// they decide otherwise, or nothing was proposed.
typedef _Proposed = ({bool decided, Future<void> Function()? write});

/// The refund of a supplier the line of [ask] is, first of all: matched to the credit chosen, or taken back with a
/// reason. At the desk the credits stand beside the movement, so nothing is asked again there.
Future<_Proposed> _askSupplierRefund(BuildContext context, BankLineAsk ask) async {
  final (:line, :commands) = (line: ask.line, commands: ask.commands);
  final money = line.supplierMoney;
  final requestId = newRequestId();
  _Proposed match(SupplierRefund credit) => (
    decided: true,
    write: () => commands.matchSupplierCredit(line, creditId: credit.creditId, requestId: requestId),
  );
  if (ask.credit case final credit?) return match(credit);
  final carries = money.refunds.isNotEmpty;
  final shownBeside = ask.page.listBeside && ask.canMatch;
  if (!carries && (money.credits.isEmpty || shownBeside || line.tillMoney.carries)) return (decided: false, write: null);
  var undo = line.status == BankLineStatus.matched;
  if (!undo) {
    final choice = await showBankSupplierRefundDialog(context, line, offerOthers: ask.canMatch);
    if (choice == null || !context.mounted) return (decided: true, write: null);
    if (choice.credit case final credit?) return match(credit);
    if (!choice.undo) return (decided: false, write: null);
    undo = true;
  }
  final why = await showBankUndoDialog(context, ask: const BankUndoAsk(link: BankLinkUndo.supplierRefund));
  return (
    decided: true,
    write: why == null
        ? null
        : () => commands.unmatchSupplierCredit(line, reason: why.reason, requestId: requestId),
  );
}

/// The other side proposed for the line of [ask]: #5286 the payment out it brought back, first when the bank's label
/// says a direct debit was returned; #5285 the other side of a transfer between own accounts; else the return. Money in
/// whose text names an open invoice asks about that invoice first: the return stands among the other ends.
Future<_Proposed> _askProposals(BuildContext context, BankLineAsk ask) async {
  final line = ask.line;
  final comesBack = line.returnCandidates.isNotEmpty;
  final returnFirst = comesBack && line.kind == BankLineKind.returnedDirectDebit;
  final namesInvoice = ask.item.suggestions.any((s) => s.basis.isNamed);
  if (returnFirst) {
    final back = await _askReturn(context, ask);
    if (back.decided || !context.mounted) return back;
  }
  if (line.pairCandidates.isNotEmpty && line.pairedLine == null) {
    final pair = await showBankPairDialog(context, line);
    if (pair == null || !context.mounted) return (decided: true, write: null);
    if (pair.other case final other?) {
      final requestId = newRequestId();
      return (decided: true, write: () => ask.commands.pair(line, other: other, requestId: requestId));
    }
  }
  if (comesBack && !returnFirst && !namesInvoice && context.mounted) return _askReturn(context, ask);
  return (decided: false, write: null);
}

/// #5286 -- the payment out the line of [ask] brought back: [decided] when the person confirmed one ([write]) or
/// cancelled; not when they decide otherwise.
Future<_Proposed> _askReturn(BuildContext context, BankLineAsk ask) async {
  final choice = await showBankReturnDialog(context, ask.line);
  if (choice == null) return (decided: true, write: null);
  final original = choice.original;
  if (original == null) return (decided: false, write: null);
  final requestId = newRequestId();
  return (
    decided: true,
    write: () => ask.commands.returnPayment(ask.line, original: original, reason: choice.reason, requestId: requestId),
  );
}

/// Money in reviewed: the review books what pays invoices itself; what settles none is asked next.
Future<Future<void> Function()?> _match(BuildContext context, BankLineAsk ask, {required bool offerPayment}) async {
  final next = await showBankSplitReview(
    context,
    item: ask.item,
    commands: ask.commands,
    page: ask.page,
    proposed: ask.proposed,
    offerOthers: offerPayment,
  );
  if (next == null || !context.mounted) return null;
  if (next.other case final other?) return _askOther(context, ask, other);
  // The payment the customer declared: the line is attached to it.
  final declared = next.declared;
  if (declared == null) return null;
  final requestId = newRequestId();
  return () => ask.commands.attachDeclared(ask.line, payment: declared, requestId: requestId);
}

/// Money in undone: a match, a customer's payment taken back, or BK1 (#5213) a line detached from a declared payment.
Future<Future<void> Function()?> _undoIn(BuildContext context, BankLineAsk ask, {required bool takeBack}) async {
  final line = ask.line;
  final detach = line.declaredPayment != null;
  final undo = await showBankUndoDialog(
    context,
    ask: BankUndoAsk(
      ofMatch: !takeBack && !detach,
      takeBack: takeBack,
      link: detach ? BankLinkUndo.detach : null,
    ),
  );
  if (undo == null) return null;
  final requestId = newRequestId();
  return () => ask.commands.unmatchIn(line, reason: undo.reason, requestId: requestId);
}

/// #5136 L3 -- a customer's payment with no invoice yet: matched here, taken back, or assigned in Invoices.
Future<Future<void> Function()?> _askRecorded(BuildContext context, BankLineAsk ask) async {
  final line = ask.line;
  final name = bankPayerName(context.l10n, line, ask.names);
  return switch (await showBankRecordedDialog(context, line: line, name: name)) {
    BankRecordedNext.match when context.mounted => _match(context, ask, offerPayment: false),
    BankRecordedNext.takeBack when context.mounted => _undoIn(context, ask, takeBack: true),
    BankRecordedNext.openInvoices when context.mounted => _goToInvoices(context),
    _ => null,
  };
}

/// #5136 L9 -- a payout's arrival or a movement set aside is reopened with a reason; a private one may become own money.
Future<Future<void> Function()?> _askReopen(BuildContext context, BankLineAsk ask) async {
  if (!await opensAgainFromPrivate(context, ask.line, commands: ask.commands.ownMoney, page: ask.page) || !context.mounted) return null;
  final undo = await showBankUndoDialog(context, ask: const BankUndoAsk(reopen: true));
  if (undo == null) return null;
  final requestId = newRequestId();
  return () => ask.commands.reopen(ask.line, reason: undo.reason, requestId: requestId);
}

Future<void> Function()? _goToInvoices(BuildContext context) {
  context.go(Routes.invoices);
  return null;
}

/// Money out reviewed: the review books what pays a bill, a refund or a recorded payment itself. The page asks for the
/// rest: the supplier's bill recorded or opened, one payment undone, set aside, or the bill of what a contract expects.
/// [paid]: the bill just recorded from the movement as right and paid, as the person typed it.
Future<Future<void> Function()?> _askOut(BuildContext context, BankLineAsk ask, {BillAsSeen? paid}) async {
  final line = ask.line;
  final workspaceId = ask.bills?.workspaceId ?? '';
  final answer = await showBankOutReview(
    context,
    item: ask.item,
    commands: ask.commands,
    page: ask.page,
    business: (workspaceId: workspaceId, canStartRecurring: ask.recurring != null && workspaceId.isNotEmpty, paid: paid),
    canRecordBill: (ask.bills?.canRecordBill ?? false) && workspaceId.isNotEmpty,
  );
  if (answer == null || !context.mounted) return null;
  // The supplier's bill recorded from the line, then matched to it.
  if (answer.expected case final expected?) {
    return recordExpectedBill(context, workspaceId, BankBillProposal.of(line), expected);
  }
  // A bill that waits: released, approved or completed on its own page, then the movements are read again.
  if (answer.waiting case final bill?) return _openBill(context, ask, bill.purchaseId);
  switch (answer.next) {
    case BankOutNext.recordBill:
      return _recordBill(context, ask);
    case BankOutNext.openBill:
      final bill = line.lineBill;
      return bill == null ? null : _openBill(context, ask, bill.purchaseId);
    case BankOutNext.recurring:
      // once saved, the movement is offered the periods the contract expects: the list is read again
      final started = await ask.recurring?.addFrom(
        context,
        workspaceId,
        ask.item.billProposal ?? BankBillProposal.of(line),
      );
      return started == true ? () async {} : null;
    case BankOutNext.undo:
      return _askUndoOut(context, ask.commands, line);
    case BankOutNext.notInvoice:
      return _askEnds(context, ask);
    case null:
      return null;
  }
}

/// Records the supplier's bill of the movement of [ask]; one typed as right and paid goes on in its review.
Future<Future<void> Function()?> _recordBill(BuildContext context, BankLineAsk ask) async {
  BillAsSeen? rightAndPaid;
  final saved = await showPurchaseBillDialog(
    context,
    ask.bills?.workspaceId ?? '',
    proposal: ask.item.billProposal,
    onRightAndPaid: (bill) => rightAndPaid = bill,
  );
  // approved and matched in the review, which says where the bill stands when a step does not go through
  if (rightAndPaid != null && context.mounted) return _askAgain(context, ask, paid: rightAndPaid);
  // The bill is saved by its own dialog: the list is read again.
  return saved == true ? () async {} : null;
}

/// Opens the page of the bill [purchaseId]. Back returns to the movement: its review opens again on what it reads now,
/// for as long as the movement is open.
Future<Future<void> Function()?> _openBill(BuildContext context, BankLineAsk ask, String purchaseId) async {
  await visitRecordOver(context, Routes.purchase(purchaseId));
  return context.mounted ? _askAgain(context, ask) : null;
}

/// Opens the review of the movement of [ask] on what it reads now, for as long as it is open; [paid] as in [_askOut].
Future<Future<void> Function()?> _askAgain(BuildContext context, BankLineAsk ask, {BillAsSeen? paid}) async {
  final BankWorkItem? now;
  try {
    final work = await ask.page.readAgain();
    now = work.items.where((i) => i.line.id == ask.line.id).firstOrNull;
  } on Object catch (e, st) {
    // the list of the movements says itself that it could not be read
    TraceLogger.instance.warn('money', 'the movement was not read again after its bill', error: e, stackTrace: st);
    return null;
  }
  if (now == null || now.line.status != BankLineStatus.open || !context.mounted) return null;
  return _askOut(context, ask.about(now), paid: paid);
}

/// What the review of money in left for: the ends that are no invoice, or the payment it is taken back.
Future<Future<void> Function()?> _askOther(BuildContext context, BankLineAsk ask, BankOtherEnd other) async => switch (other) {
  BankOtherEnd.notInvoice => _askEnds(context, ask),
  // Where it paid invoices the breakdown has the undo of each; else the payment itself goes.
  BankOtherEnd.takeBack =>
    ask.line.allocations.isEmpty ? _undoIn(context, ask, takeBack: true) : _askAllocated(context, ask),
};

/// The ends of a movement that is no invoice. What is left of it is booked on their page; a customer's payment (L3), a
/// payout's arrival (L6) and set aside (L8) are written from here.
Future<Future<void> Function()?> _askEnds(BuildContext context, BankLineAsk ask) async {
  final (commands, line, workspaceId) = (ask.commands, ask.line, ask.bills?.workspaceId ?? '');
  final chosen = await showBankLineEnds(
    context,
    line: line,
    commands: commands,
    page: ask.page,
    business: (workspaceId: workspaceId, canRecordBill: (ask.bills?.canRecordBill ?? false) && workspaceId.isNotEmpty),
    before: ask.before,
  );
  if (chosen == null || !context.mounted) return null;
  final requestId = newRequestId();
  switch (chosen.end) {
    case BankEnd.payment:
      final memberId = await showBankPayerDialog(context, workspaceId: workspaceId);
      return memberId == null ? null : () => commands.takeAsPayment(line, memberId: memberId, requestId: requestId);
    case BankEnd.payout:
      final payout = await showBankPayoutDialog(context, line);
      return payout == null ? null : () => commands.linkPayout(line, payout: payout, requestId: requestId);
    case BankEnd.returned:
      return (await _askReturn(context, ask)).write;
    case BankEnd.tillDeposit:
      return (await askBankTillDeposit(context, line, commands: commands.tillDeposits, wanted: true)).write;
    case BankEnd.recordBill:
      return _recordBill(context, ask);
    case BankEnd.invoices:
      return _goToInvoices(context);
    case BankEnd.setAside:
      final aside = chosen.aside;
      return aside == null ? null : () => commands.setAside(line, kind: aside.kind, note: aside.note, requestId: requestId);
  }
}

/// A reconciled movement out undone: the link alone, or with the bill's payment it made.
Future<Future<void> Function()?> _askUndoOut(
  BuildContext context,
  BankImportCommands commands,
  StoredBankLine line,
) async {
  final undo = await showBankUndoDialog(
    context,
    ask: BankUndoAsk(
      offerBillReversal: line.billPayment,
      link: line.isRefund ? BankLinkUndo.refund : null,
      // #5202 -- a movement that carries several payments asks which one.
      several: line.payments.length > 1 ? (payments: line.payments, currency: line.currency) : null,
    ),
  );
  if (undo == null) return null;
  final requestId = newRequestId();
  // BK1 (#5204) -- a refund's movement is opened again; the refund stays recorded.
  if (line.isRefund) return () => commands.unreconcileRefund(line, reason: undo.reason, requestId: requestId);
  final payment = undo.paymentId;
  return undo.reverseBill
      ? () => commands.reverseBillPayment(line, reason: undo.reason, requestId: requestId, paymentId: payment)
      : () => commands.unreconcileOut(line, reason: undo.reason, requestId: requestId, paymentId: payment);
}
