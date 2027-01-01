// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The review of a movement out: what the bank wrote on top, below it the bill,
// the refund or the recorded payment it paid. What pays one of them is sent
// from here, so a failure leaves the choice as it was. What needs more words
// (a new bill, an undo, set aside) is answered to the page, which asks.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../application/bank_bill_paid.dart' show BillAsSeen;
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_split_proposal.dart';
import '../../domain/purchase_obligation.dart' show ObligationHold;
import '../bank_labels.dart';
import 'bank_bill_paid.dart';
import 'bank_invoice_list.dart';
import 'bank_out_expected.dart';
import 'bank_review_sending.dart';

/// What the person does next from a movement out instead of saying what it paid: record the supplier's bill, open the
/// bill recorded from it, undo one of its payments, see the ends that are no bill, or enter it as a cost that comes back regularly.
enum BankOutNext { recordBill, openBill, undo, notInvoice, recurring }

/// What the page asks next: the [next] act, the bill of what a contract [expected], or a [waiting] bill opened.
typedef BankOutAnswer = ({BankOutNext? next, ExpectedOccurrence? expected, WaitingBill? waiting});

/// Opens the review of [item], open money out, as a task. [canRecordBill]: the person may record a supplier's bill.
/// [business]: which one, whether the person may start a cost that comes back, and the bill just recorded as right and paid
/// ([paid]), whose steps start as the review opens.
/// Null when the person left, or when the review booked the movement itself.
Future<BankOutAnswer?> showBankOutReview(
  BuildContext context, {
  required BankWorkItem item,
  required BankImportCommands commands,
  required BankReviewPage page,
  ({String workspaceId, bool canStartRecurring, BillAsSeen? paid}) business = (workspaceId: '', canStartRecurring: false, paid: null),
  bool canRecordBill = false,
}) => showTask<BankOutAnswer>(
  context,
  size: TaskSize.beside,
  builder: (_) => _BankOutReview(
    item: item,
    commands: commands,
    page: page,
    workspaceId: business.workspaceId,
    paid: business.paid,
    canRecordBill: canRecordBill,
    canStartRecurring: business.canStartRecurring,
  ),
);

/// The choice of [refund] across the lists. One credit note may be paid back in several parts, so the part counts too.
String _refundChoice(RefundCandidate refund) => 'r:${refund.invoiceId}:${refund.refundId ?? ''}';

class _BankOutReview extends StatefulWidget {
  const _BankOutReview({
    required this.item,
    required this.commands,
    required this.page,
    required this.workspaceId,
    required this.paid,
    required this.canRecordBill,
    required this.canStartRecurring,
  });

  final BankWorkItem item;
  final BankImportCommands commands;
  final BankReviewPage page;
  final String workspaceId;

  /// The bill whose steps start by themselves.
  final BillAsSeen? paid;
  final bool canRecordBill;

  /// The person may enter a cost the business pays regularly.
  final bool canStartRecurring;

  @override
  State<_BankOutReview> createState() => _BankOutReviewState();
}

class _BankOutReviewState extends State<_BankOutReview> with BankReviewSending<_BankOutReview> {
  late final StoredBankLine _line = widget.item.line;
  late final _proposal = BankOutProposal.of(widget.item);
  final _focus = FocusNode(debugLabel: 'bank-review');

  /// One request id per choice: the same choice sent again is booked once.
  final _requestIds = <String, String>{};

  /// `p:` a recorded payment, `b:` a bill, `c:` a bill a credit note lowered, `r:` a refund, `e:` what a contract expects: one
  /// choice across the lists.
  late String? _id = _firstChoice();

  @override
  BankReviewPage get page => widget.page;

  /// What is ticked when the review opens: the bill recorded from this movement, what its text names, or the only
  /// recorded payment when nothing else fits. Everything else is left to the person.
  String? _firstChoice() {
    final own = _line.billCandidates.where((b) => b.obligationId == _line.lineBill?.obligationId).firstOrNull;
    if (own != null) return 'b:${own.obligationId}';
    if (_proposal.chosen) {
      return switch (_proposal) {
        BankOutProposal(:final bill?) => 'b:${bill.obligationId}',
        BankOutProposal(:final refund?) => _refundChoice(refund),
        _ => null,
      };
    }
    final alone = _line.billCandidates.isEmpty && _line.refundCandidates.isEmpty && _line.outgoingCandidates.length == 1;
    return alone ? 'p:${_line.outgoingCandidates.single.id}' : null;
  }

  BillCandidate? get _bill =>
      _line.billCandidates.where((b) => 'b:${b.obligationId}' == _id).firstOrNull ??
      _crossed.where((b) => 'c:${b.obligationId}' == _id).firstOrNull;

  /// The bills a credit note lowered and the movement pays all the same.
  List<BillCandidate> get _crossed => _line.supplierMoney.crossedBills;
  RefundCandidate? get _refund => _line.refundCandidates.where((r) => _refundChoice(r) == _id).firstOrNull;
  OutgoingCandidate? get _payment => _line.outgoingCandidates.where((p) => 'p:${p.id}' == _id).firstOrNull;
  ExpectedOccurrence? get _expectedChoice => _expected.where((e) => 'e:${e.id}' == _id).firstOrNull;

  /// What a contract expects, for who records the bill it becomes.
  List<ExpectedOccurrence> get _expected =>
      widget.canRecordBill && _line.lineBill == null ? _line.expectedCandidates : const [];

  /// What the movement pays of [bill]: what is left of the movement, never more than the bill takes.
  int _paidOf(BillCandidate bill) => math.min(_line.leftCents, bill.payableCents);

  /// How [bill] is called: its number, else its supplier.
  String _nameOf(BillCandidate bill) => bill.reference.isEmpty ? bill.supplier : bill.reference;

  String _amount(int cents) => appFormatOf(context).moneyIn(_line.currency).formatMinor(cents);

  String _day(DateTime? day) => day == null ? '' : appFormatOf(context).dates(DateShape.date).format(day);

  @override
  void initState() {
    super.initState();
    // The review takes the focus once it is drawn, so a screen reader and the keyboard start there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focus.requestFocus();
    });
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Future<BankLineStatus?> book() async {
    final requestId = _requestIds.putIfAbsent(_id ?? '', newRequestId);
    if (_bill case final bill?) return widget.commands.payBill(_line, bill: bill, requestId: requestId);
    if (_refund case final refund?) return widget.commands.reconcileRefund(_line, refund: refund, requestId: requestId);
    final payment = _payment;
    if (payment == null) return null;
    // This one has no request id: the movement is read before it is sent again.
    if (failedBefore) {
      if (await bookedStatus() case final found?) return found;
    }
    return widget.commands.reconcileOut(_line, outgoingPaymentId: payment.id);
  }

  @override
  Future<BankLineStatus?> bookedStatus() async {
    final work = await widget.page.readAgain();
    final now = work.items.where((i) => i.line.id == _line.id).firstOrNull?.line;
    if (now == null) return null;
    final before = {for (final p in _line.payments) p.id};
    final added = now.payments.where((p) => !before.contains(p.id));
    final booked = switch ((_bill, _refund)) {
      // The payment of a bill carries no bill id, so the amount it was to pay tells it.
      (final bill?, _) =>
        added.any((p) => p.billPayment && p.amountCents == _paidOf(bill)) || (now.payments.isEmpty && now.billPayment),
      (_, final refund?) =>
        now.isRefund &&
            now.invoiceId == refund.invoiceId &&
            (now.refund?.refundId == null || now.refund?.refundId == refund.refundId),
      _ => now.status == BankLineStatus.reconciled && !now.isRefund && !now.billPayment,
    };
    return booked ? now.status : null;
  }

  @override
  String bookedText({required bool waits}) {
    final l10n = context.l10n;
    if (_refund case final refund?) return l10n.bankLineRefund(refund.number);
    final bill = _bill;
    if (bill == null) return l10n.bankLineReconciled;
    if (waits) return l10n.bankLineAllocatedPending('${_nameOf(bill)}, ${_amount(_paidOf(bill))}');
    final due = math.max(bill.remainingCents - _paidOf(bill), 0);
    return due > 0 ? l10n.bankReviewPays(_nameOf(bill), _amount(due)) : l10n.bankReviewSettles(_nameOf(bill));
  }

  /// Leaves the review with what the page asks next.
  void _answer({BankOutNext? next, ExpectedOccurrence? expected, WaitingBill? waiting}) =>
      Navigator.of(context).pop<BankOutAnswer>((next: next, expected: expected, waiting: waiting));

  /// The one press for the bill [purchaseId]; nothing without a business to ask who may approve it.
  List<Widget> _paidPress(String purchaseId) => [
    if (widget.workspaceId.isNotEmpty)
      BankBillPaidPress(
        key: ValueKey('bank-bill-paid-$purchaseId'),
        workspaceId: widget.workspaceId,
        purchaseId: purchaseId,
        line: _line,
        commands: widget.commands,
        page: widget.page,
        entered: widget.paid?.purchaseId == purchaseId ? widget.paid : null,
      ),
  ];

  /// The bill recorded from this movement and the bills of its payee and amount that wait, each with the one press or why
  /// there is none, and the way to it.
  List<Widget> _waiting({required bool enabled}) {
    final l10n = context.l10n;
    final waiting = _line.supplierMoney.waitingBills;
    final own = _line.lineBill?.purchaseId ?? widget.paid?.purchaseId;
    return [
      if (own != null && !waiting.any((b) => b.purchaseId == own)) ..._paidPress(own),
      for (final b in waiting) ...[
        Text(_waitingWords(b), key: ValueKey('bank-out-waiting-${b.purchaseId}')),
        const FormGap.small(),
        if (b.state != WaitingBillState.held) ..._paidPress(b.purchaseId),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton(
            key: ValueKey('bank-out-open-waiting-${b.purchaseId}'),
            onPressed: enabled ? () => _answer(waiting: b) : null,
            child: Text(l10n.bankOutOpenBill),
          ),
        ),
        const FormGap.small(),
      ],
    ];
  }

  /// Which bill waits and for what.
  String _waitingWords(WaitingBill b) {
    final l10n = context.l10n;
    final (name, amount) = (b.reference.isEmpty ? b.supplier : b.reference, _amount(b.amountCents));
    return switch (b.state) {
      WaitingBillState.held => l10n.bankOutBillHeld(
        name,
        amount,
        b.holdReason == ObligationHold.variance ? l10n.bankOutHoldVariance : l10n.bankOutHoldOther,
      ),
      WaitingBillState.pending => l10n.bankOutBillWaits(name, amount),
      WaitingBillState.draft => l10n.bankOutBillDraft(name, amount),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final idle = sending == BankSending.no;
    return TaskChoice(
      title: l10n.bankSplitReviewTitle,
      content: Focus(
        focusNode: _focus,
        child: Column(
          key: const ValueKey('bank-out-review'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BankMovementFacts(line: _line),
            const FormGap.small(),
            // A movement partly used already: how much of it is left.
            if (_line.isPartlyMapped)
              Text(l10n.bankLineLeftToMap(_amount(_line.leftCents), _amount(-_line.amountCents)), key: const ValueKey('bank-out-left')),
            ..._waiting(enabled: idle),
            ..._chosenFacts(),
            ..._choices(enabled: idle),
            _nextActs(enabled: idle),
            ...sendingNotes(),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-out-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        _mainButton(),
      ],
    );
  }

  /// What was chosen, above the lists: the bill with its equation, or the refund with what stays to pay back.
  List<Widget> _chosenFacts() {
    final l10n = context.l10n;
    final (String title, String facts) = switch ((_bill, _refund)) {
      (final bill?, _) when bill.creditedCents > 0 => (
        _headOf(bill),
        l10n.bankOutCrossedOwes(_amount(_paidOf(bill)), _amount(_paidOf(bill) - bill.remainingCents)),
      ),
      (final bill?, _) => (
        _headOf(bill),
        l10n.bankOutEquation(
          _amount(bill.remainingCents),
          _amount(_paidOf(bill)),
          _amount(bill.remainingCents - _paidOf(bill)),
        ),
      ),
      (_, final refund?) => ('${refund.customer} · ${refund.number}', _refundFacts(refund)),
      _ => ('', ''),
    };
    if (title.isEmpty) return const [];
    return [
      Text(title, key: const ValueKey('bank-out-chosen'), style: Theme.of(context).textTheme.titleSmall),
      Text(facts, key: const ValueKey('bank-out-equation')),
      const FormGap.small(),
    ];
  }

  /// The supplier of [bill] and its number.
  String _headOf(BillCandidate bill) => [bill.supplier, if (bill.reference.isNotEmpty) bill.reference].join(' · ');

  /// The day of [refund]; for a part of a credit note also what stays to pay back.
  String _refundFacts(RefundCandidate refund) => switch (refund.leftCents) {
    final left? when left > 0 => context.l10n.bankOutRefundPart(_amount(refund.amountCents), _day(refund.refundedOn), _amount(left)),
    _ => context.l10n.bankOutRefundLine(refund.number, _day(refund.refundedOn)),
  };

  /// The recorded payments, the bills, the refunds and what contracts expect, the proposed one first in its list.
  List<Widget> _choices({required bool enabled}) {
    final l10n = context.l10n;
    final (:outgoingCandidates, :billCandidates, :refundCandidates) = (
      outgoingCandidates: _line.outgoingCandidates,
      billCandidates: _line.billCandidates,
      refundCandidates: _line.refundCandidates,
    );
    if (outgoingCandidates.isEmpty && billCandidates.isEmpty && refundCandidates.isEmpty && _crossed.isEmpty && _expected.isEmpty) {
      if (_line.supplierMoney.waitingBills.isNotEmpty) return const [];
      return [Text(l10n.bankOutNone, key: const ValueKey('bank-out-none'))];
    }
    final style = Theme.of(context).textTheme.titleSmall;
    final proposed = _proposal.bill;
    final bills = [?proposed, ...billCandidates.where((b) => b.obligationId != proposed?.obligationId)];
    return [
      RadioGroup<String>(
        key: const ValueKey('bank-out-group'),
        groupValue: _id,
        onChanged: (v) => setState(() {
          if (!enabled) return;
          _id = v;
          problem = null;
        }),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (outgoingCandidates.isNotEmpty && (bills.isNotEmpty || _crossed.isNotEmpty || refundCandidates.isNotEmpty))
              Text(l10n.bankOutPaymentsHeading, style: style),
            for (final c in outgoingCandidates)
              RadioRow<String>(
                key: ValueKey('bank-out-${c.id}'),
                value: 'p:${c.id}',
                title: Text('${c.payee} · ${_amount(c.amountCents)}'),
                subtitle: Text([_day(c.paidOn), if (c.reference.isNotEmpty) c.reference].join(' · ')),
              ),
            if (bills.isNotEmpty) Text(l10n.bankOutBillsHeading, style: style),
            for (final b in bills)
              RadioRow<String>(
                key: ValueKey('bank-out-bill-${b.obligationId}'),
                value: 'b:${b.obligationId}',
                title: Text('${b.supplier} · ${_amount(b.amountCents)}'),
                subtitle: Text(_billFacts(b)),
              ),
            if (_crossed.isNotEmpty) Text(l10n.bankOutCrossedHeading, style: style),
            for (final b in _crossed)
              RadioRow<String>(
                key: ValueKey('bank-out-crossed-${b.obligationId}'),
                value: 'c:${b.obligationId}',
                title: Text('${b.supplier} · ${_amount(b.amountCents)}'),
                subtitle: Text(l10n.bankOutCrossedFacts(_whatOf(b), _amount(b.creditedCents), _amount(b.remainingCents))),
              ),
            if (refundCandidates.isNotEmpty) Text(l10n.bankOutRefundsHeading, style: style),
            for (final r in refundCandidates)
              RadioRow<String>(
                key: ValueKey(['bank-out-refund', r.invoiceId, ?r.refundId].join('-')),
                value: _refundChoice(r),
                title: Text('${r.customer} · ${r.number} · ${_amount(r.amountCents)}'),
                subtitle: Text([if (r == _proposal.refund && !_proposal.chosen) l10n.bankOutProposed, _refundFacts(r)].join(' · ')),
              ),
            if (_expected.isNotEmpty) BankOutExpectedOptions(line: _line),
          ],
        ),
      ),
    ];
  }

  /// The number of [bill] and when it is due; its supplier's words when it has neither.
  String _whatOf(BillCandidate bill) => switch ([
    if (bill.reference.isNotEmpty) bill.reference,
    if (bill.dueOn != null) context.l10n.bankOutBillDue(_day(bill.dueOn)),
  ]) {
    [] => bill.supplier,
    final facts => facts.join(' · '),
  };

  /// The number of [bill], when it is due, why it is proposed, and what it owes.
  String _billFacts(BillCandidate bill) {
    final l10n = context.l10n;
    final suggested = widget.item.suggestedBill;
    final what = [
      if (bill == _proposal.bill && !_proposal.chosen) l10n.bankOutProposed,
      if (bill.reference.isNotEmpty) bill.reference,
      if (bill.dueOn != null) l10n.bankOutBillDue(_day(bill.dueOn)),
      if (suggested != null && suggested.bill.obligationId == bill.obligationId) bankBillBasisLabel(l10n, suggested.basis),
    ].join(' · ');
    return l10n.bankOutBillLeft(what, _amount(bill.remainingCents));
  }

  /// What the person can do instead: record or open the bill, undo a payment, set the movement aside.
  Widget _nextActs({required bool enabled}) {
    final l10n = context.l10n;
    Widget act(String key, String label, BankOutNext next) => OutlinedButton(
      key: ValueKey(key),
      onPressed: enabled ? () => _answer(next: next) : null,
      child: Text(label),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        children: [
          if (_line.lineBill != null)
            act('bank-out-open-bill', l10n.bankOutOpenBill, BankOutNext.openBill)
          else if (widget.canRecordBill)
            act('bank-out-record-bill', l10n.bankOutRecordBill, BankOutNext.recordBill),
          if (widget.canStartRecurring && _line.lineBill == null)
            act('bank-out-recurring', l10n.recurringCostComesBack, BankOutNext.recurring),
          // A movement partly used is undone payment by payment; what is left of it may still be a cost.
          if (_line.payments.isNotEmpty) act('bank-out-undo', l10n.bankOutUndoPayment, BankOutNext.undo),
          act('bank-not-invoice', l10n.bankNotInvoice, BankOutNext.notInvoice),
        ],
      ),
    );
  }

  /// The one next act, by its name; what a contract expects goes on to its bill.
  Widget _mainButton() {
    final l10n = context.l10n;
    final expected = _expectedChoice;
    final (String label, VoidCallback? act) = switch ((_bill, _refund, _payment)) {
      (final bill?, _, _) => (l10n.bankOutConfirmBill(_amount(_paidOf(bill)), _nameOf(bill)), send),
      (_, final refund?, _) => (l10n.bankOutConfirmRefund(_amount(refund.amountCents), refund.number), send),
      (_, _, final payment?) => (l10n.bankOutConfirmPayment(_amount(payment.amountCents), payment.payee), send),
      _ => (l10n.bankMatchConfirm, expected == null ? null : () => _answer(expected: expected)),
    };
    return sendingButton(key: 'bank-out-confirm', label: label, act: act);
  }
}
