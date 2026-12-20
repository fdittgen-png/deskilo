// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — the person's decision on one movement: whether a movement that
// resembles another statement's is a duplicate; which payment reported as
// made a movement out reconciles, and why that reconciliation is undone. Each
// is one choice or one value, a dialog; which invoice money in settles is a
// form, a task (bank_match_task.dart).
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart';
import '../bank_labels.dart';
import 'bank_out_expected.dart';

/// Whether a movement that resembles another statement's is a duplicate
/// (true), a second genuine movement (false), or undecided (null).
Future<bool?> showBankReviewDialog(BuildContext context) => showAppDialog<bool>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(l10n.bankReviewTitle),
      content: Text(l10n.bankReviewBody),
      actions: [
        TextButton(
          key: const ValueKey('bank-review-duplicate'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.bankReviewDuplicate),
        ),
        FilledButton(
          key: const ValueKey('bank-review-keep'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.bankReviewKeep),
        ),
      ],
    );
  },
);

/// #5201, #5202 -- what the person does next from a movement out instead of
/// mapping it: record the supplier's bill, open the bill recorded from it,
/// or undo one of its payments.
enum BankOutNext { recordBill, openBill, undo }

/// What a movement out becomes: a payment reported as made it reconciles
/// ([paymentId]), or #5136 L5 an open bill it pays ([bill]), or L8 set aside,
/// or BK1 (#5204) the refund paid on a credit note ([refund]), or [next]; #5203 what a contract expects ([expected]).
typedef BankOutChoice = ({
  String? paymentId,
  BillCandidate? bill,
  bool setAside,
  RefundCandidate? refund,
  BankOutNext? next,
  ExpectedOccurrence? expected,
});

/// What a movement out reconciles or pays; null when nothing is chosen.
/// #5201 -- [canRecordBill]: the person may record a supplier's bill.
Future<BankOutChoice?> showBankOutDialog(BuildContext context, StoredBankLine line, {bool canRecordBill = false}) =>
    showAppDialog<BankOutChoice>(
      context: context,
      builder: (_) => _BankOutDialog(line: line, canRecordBill: canRecordBill),
    );

BankOutChoice _next(BankOutNext next) =>
    (paymentId: null, bill: null, setAside: false, refund: null, next: next, expected: null);

class _BankOutDialog extends StatefulWidget {
  const _BankOutDialog({required this.line, this.canRecordBill = false});

  final StoredBankLine line;
  final bool canRecordBill;

  @override
  State<_BankOutDialog> createState() => _BankOutDialogState();
}

class _BankOutDialogState extends State<_BankOutDialog> {
  late final _suggested = suggestedBill(
    widget.line.billCandidates,
    amountCents: widget.line.amountCents,
    counterpartyName: widget.line.counterpartyName,
  );

  /// #5201 -- the approved bill recorded from the line, when it is among the bills it may pay.
  late final _ownBill = widget.line.billCandidates
      .where((b) => b.obligationId == widget.line.lineBill?.obligationId)
      .firstOrNull;

  /// `p:<payment id>`, `b:<bill id>` or `r:<credit note id>`: one choice across the lists.
  late String? _id = switch ((widget.line.outgoingCandidates, _suggested)) {
    _ when _ownBill != null => 'b:${_ownBill.obligationId}',
    _ when widget.line.refundCandidates.isNotEmpty => null,
    ([final only], _) when widget.line.billCandidates.isEmpty => 'p:${only.id}',
    ([], final s?) => 'b:${s.bill.obligationId}',
    _ => null,
  };

  /// #5203 -- what a contract expects, for who records the bill it becomes.
  List<ExpectedOccurrence> get _expected =>
      widget.canRecordBill && widget.line.lineBill == null ? widget.line.expectedCandidates : const [];

  BankOutChoice? get _choice {
    final id = _id;
    if (id == null) return null;
    final bill = widget.line.billCandidates.where((b) => 'b:${b.obligationId}' == id).firstOrNull;
    final refund = widget.line.refundCandidates.where((r) => 'r:${r.invoiceId}' == id).firstOrNull;
    final expected = _expected.where((e) => 'e:${e.id}' == id).firstOrNull;
    return (
      paymentId: bill == null && refund == null && expected == null ? id.substring(2) : null,
      bill: bill,
      setAside: false,
      refund: refund,
      next: null,
      expected: expected,
    );
  }

  /// #5201, #5202 -- what the person does next instead of mapping the line.
  List<Widget> _nextActions(BuildContext context, StoredBankLine line) {
    final l10n = context.l10n;
    return [
      // #5201 -- a debit with no bill behind it: the supplier's bill, recorded from the line.
      if (widget.canRecordBill && line.lineBill == null)
        TextButton(
          key: const ValueKey('bank-out-record-bill'),
          onPressed: () => Navigator.of(context).pop(_next(BankOutNext.recordBill)),
          child: Text(l10n.bankOutRecordBill),
        ),
      if (line.lineBill != null)
        TextButton(
          key: const ValueKey('bank-out-open-bill'),
          onPressed: () => Navigator.of(context).pop(_next(BankOutNext.openBill)),
          child: Text(l10n.bankOutOpenBill),
        ),
      // #5202 -- a debit partly mapped is undone payment by payment; it is not set aside.
      if (line.payments.isNotEmpty)
        TextButton(
          key: const ValueKey('bank-out-undo'),
          onPressed: () => Navigator.of(context).pop(_next(BankOutNext.undo)),
          child: Text(l10n.bankOutUndoPayment),
        )
      else
        // #5136 L8 -- a fee, a tax, a transfer between own accounts: set aside, with no payment.
        TextButton(
          key: const ValueKey('bank-out-set-aside'),
          onPressed: () => Navigator.of(context).pop<BankOutChoice>(
            (paymentId: null, bill: null, setAside: true, refund: null, next: null, expected: null),
          ),
          child: Text(l10n.bankSetAsideAction),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final line = widget.line;
    final none = line.outgoingCandidates.isEmpty && line.billCandidates.isEmpty && line.refundCandidates.isEmpty &&
        _expected.isEmpty;
    return AlertDialog(
      title: Text(l10n.bankOutTitle),
      content: SingleChildScrollView(
        child: none
            ? Text(l10n.bankOutNone, key: const ValueKey('bank-out-none'))
            : RadioGroup<String>(
                key: const ValueKey('bank-out-group'),
                groupValue: _id,
                onChanged: (v) => setState(() => _id = v),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _BankOutOptions(line: line, suggested: _suggested?.bill, basis: _suggested?.basis),
                    if (_expected.isNotEmpty) BankOutExpectedOptions(line: line), // #5203 -- under the bills
                  ],
                ),
              ),
      ),
      actions: [
        ..._nextActions(context, line),
        TextButton(
          key: const ValueKey('bank-out-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('bank-out-confirm'),
          onPressed: _choice == null ? null : () => Navigator.of(context).pop(_choice),
          child: Text(l10n.bankMatchConfirm),
        ),
      ],
    );
  }
}

/// The payments, bills and refunds a movement out may take, each a radio of
/// the dialog's group; #5202 first how much of the movement is left.
class _BankOutOptions extends StatelessWidget {
  const _BankOutOptions({required this.line, this.suggested, this.basis});

  final StoredBankLine line;
  final BillCandidate? suggested;
  final BillMatchBasis? basis;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(line.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    final candidates = line.outgoingCandidates;
    final bills = line.billCandidates;
    final refunds = line.refundCandidates;
    final style = Theme.of(context).textTheme.titleSmall;
    String billLine(BillCandidate b) {
      final due = b.dueOn;
      final what = [
        if (b.reference.isNotEmpty) b.reference,
        if (due != null) l10n.bankOutBillDue(day.format(due)),
        if (suggested == b && basis != null) bankBillBasisLabel(l10n, basis!),
      ].join(' · ');
      return l10n.bankOutBillLeft(what, money.formatMinor(b.remainingCents));
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // #5202 -- a debit partly mapped: how much of it is left.
        if (line.isPartlyMapped)
          Text(
            l10n.bankLineLeftToMap(money.formatMinor(line.leftCents), money.formatMinor(-line.amountCents)),
            key: const ValueKey('bank-out-left'),
          ),
        if (candidates.isNotEmpty && (bills.isNotEmpty || refunds.isNotEmpty))
          Text(l10n.bankOutPaymentsHeading, style: style),
        for (final c in candidates)
          RadioListTile<String>(
            key: ValueKey('bank-out-${c.id}'),
            value: 'p:${c.id}',
            contentPadding: EdgeInsets.zero,
            title: Text('${c.payee} · ${money.formatMinor(c.amountCents)}'),
            subtitle: Text(c.reference.isEmpty ? day.format(c.paidOn) : '${day.format(c.paidOn)} · ${c.reference}'),
          ),
        if (bills.isNotEmpty) Text(l10n.bankOutBillsHeading, style: style),
        for (final b in bills)
          RadioListTile<String>(
            key: ValueKey('bank-out-bill-${b.obligationId}'),
            value: 'b:${b.obligationId}',
            contentPadding: EdgeInsets.zero,
            title: Text('${b.supplier} · ${money.formatMinor(b.amountCents)}'),
            subtitle: Text(billLine(b)),
          ),
        // BK1 (#5204) -- a refund paid on a credit note: none is chosen for the person.
        if (refunds.isNotEmpty) Text(l10n.bankOutRefundsHeading, style: style),
        for (final r in refunds)
          RadioListTile<String>(
            key: ValueKey('bank-out-refund-${r.invoiceId}'),
            value: 'r:${r.invoiceId}',
            contentPadding: EdgeInsets.zero,
            title: Text('${r.customer} · ${money.formatMinor(r.amountCents)}'),
            subtitle: Text(l10n.bankOutRefundLine(r.number, r.refundedOn == null ? '' : day.format(r.refundedOn!))),
          ),
      ],
    );
  }
}

/// Why a decision is undone, and #5136 L5 whether the payment of the bill
/// the movement paid is reversed too; #5202 [paymentId] the payment undone
/// of a movement that carries several (null: its only one).
typedef BankUndoChoice = ({String reason, bool reverseBill, String? paymentId});

/// Why the reconciliation of a movement out is undone (or, with [ofMatch],
/// the match of a movement in; with [takeBack], a customer's payment taken
/// back; #5136 with [reopen], a payout's arrival or a movement set aside
/// reopened; BK1 with [link], a movement detached from a declared payment or
/// a refund's movement reopened); [offerBillReversal] offers to
/// reverse the bill's payment too. Null when the person keeps it.
Future<BankUndoChoice?> showBankUndoDialog(BuildContext context, {BankUndoAsk ask = const BankUndoAsk()}) =>
    showAppDialog<BankUndoChoice>(
      context: context,
      builder: (_) => _BankUndoDialog(
        ofMatch: ask.ofMatch,
        takeBack: ask.takeBack,
        offerBillReversal: ask.offerBillReversal,
        reopen: ask.reopen,
        link: ask.link,
        payments: ask.several?.payments ?? const [],
        currency: ask.several?.currency ?? '',
      ),
    );

/// What an undo asks about: the words of what is undone, whether the bill's
/// payment may be reversed too, and #5202 the payments of a movement that
/// carries several, in its currency.
class BankUndoAsk {
  const BankUndoAsk({
    this.ofMatch = false,
    this.takeBack = false,
    this.offerBillReversal = false,
    this.reopen = false,
    this.link,
    this.several,
  });

  final bool ofMatch;
  final bool takeBack;
  final bool offerBillReversal;
  final bool reopen;
  final BankLinkUndo? link;
  final ({List<BankLinePayment> payments, String currency})? several;
}

/// BK1 -- the undo of a link: a movement detached from a declared payment
/// (#5213), or a refund's movement reopened (#5204).
enum BankLinkUndo { detach, refund }

class _BankUndoDialog extends StatefulWidget {
  const _BankUndoDialog({
    required this.ofMatch,
    this.takeBack = false,
    this.offerBillReversal = false,
    this.reopen = false,
    this.link,
    this.payments = const [],
    this.currency = '',
  });

  /// #5202 -- the payments of a movement that carries several: one is picked, in [currency].
  final List<BankLinePayment> payments;
  final String currency;

  /// BK1 -- the words of a link undone.
  final BankLinkUndo? link;

  /// #5136 L6, L8 -- the words of a movement reopened.
  final bool reopen;

  /// Money in: the words are those of a match, not of a reconciliation.
  final bool ofMatch;

  /// #5136 L3 -- the words of a customer's payment taken back.
  final bool takeBack;

  /// #5136 L5 -- the movement paid a bill: its payment may be reversed too.
  final bool offerBillReversal;

  @override
  State<_BankUndoDialog> createState() => _BankUndoDialogState();
}

class _BankUndoDialogState extends State<_BankUndoDialog> {
  final _reason = TextEditingController();
  String? _error;
  bool _reverseBill = false;

  /// #5202 -- the payment undone, when the movement carries several.
  late String? _payment = widget.payments.length == 1 ? widget.payments.single.id : null;

  bool get _several => widget.payments.length > 1;

  /// Whether the bill's payment may be reversed too: the one picked pays a bill.
  bool get _offersBill => _several
      ? widget.payments.any((p) => p.id == _payment && p.billPayment)
      : widget.offerBillReversal;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  void _submit() {
    final reason = _reason.text.trim();
    if (reason.isEmpty) {
      final l10n = context.l10n;
      setState(
        () => _error = widget.ofMatch || widget.takeBack || widget.link == BankLinkUndo.detach
            ? l10n.bankUnmatchReasonRequired
            : l10n.bankUndoReasonRequired,
      );
      return;
    }
    if (_several && _payment == null) return;
    Navigator.of(context).pop<BankUndoChoice>((
      reason: reason,
      reverseBill: _reverseBill && _offersBill,
      paymentId: _several ? _payment : null,
    ));
  }

  /// The title, body and button of what is undone.
  ({String title, String body, String confirm}) _words(AppLocalizations l10n) => switch (widget) {
    _BankUndoDialog(link: BankLinkUndo.detach) => (
      title: l10n.bankDetachTitle,
      body: l10n.bankDetachBody,
      confirm: l10n.bankDetachConfirm,
    ),
    _BankUndoDialog(link: BankLinkUndo.refund) => (
      title: l10n.bankUndoTitle,
      body: l10n.bankUndoRefundBody,
      confirm: l10n.bankUndoConfirm,
    ),
    _BankUndoDialog(reopen: true) => (
      title: l10n.bankReopenTitle,
      body: l10n.bankReopenBody,
      confirm: l10n.bankReopenConfirm,
    ),
    _BankUndoDialog(takeBack: true) => (
      title: l10n.bankTakeBackTitle,
      body: l10n.bankTakeBackBody,
      confirm: l10n.bankRecordedTakeBack,
    ),
    _BankUndoDialog(ofMatch: true) => (
      title: l10n.bankUnmatchTitle,
      body: l10n.bankUnmatchBody,
      confirm: l10n.bankUnmatchConfirm,
    ),
    _ => (title: l10n.bankUndoTitle, body: l10n.bankUndoBody, confirm: l10n.bankUndoConfirm),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final words = _words(l10n);
    return AlertDialog(
      title: Text(words.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(words.body),
            if (_several) ...[
              const FormGap.small(),
              Text(l10n.bankUndoWhichPayment),
              RadioGroup<String>(
                key: const ValueKey('bank-undo-payments'),
                groupValue: _payment,
                onChanged: (v) => setState(() => _payment = v),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final p in widget.payments)
                      RadioListTile<String>(
                        key: ValueKey('bank-undo-payment-${p.id}'),
                        value: p.id,
                        contentPadding: EdgeInsets.zero,
                        title: Text([p.payee, if (p.reference.isNotEmpty) p.reference].join(' · ')),
                        subtitle: Text(appFormatOf(context).moneyIn(widget.currency).formatMinor(p.amountCents)),
                      ),
                  ],
                ),
              ),
            ],
            if (_offersBill)
              SwitchListTile(
                key: const ValueKey('bank-undo-reverse-bill'),
                contentPadding: EdgeInsets.zero,
                value: _reverseBill,
                onChanged: (v) => setState(() => _reverseBill = v),
                title: Text(l10n.bankUndoReverseBill),
              ),
            const FormGap.small(),
            AppTextField(
              key: const ValueKey('bank-undo-reason'),
              controller: _reason,
              label: l10n.bankUndoReasonLabel,
              error: _error,
              maxLines: 2,
              maxLength: BankColumnWidths.unreconcileReason,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-undo-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(key: const ValueKey('bank-undo-confirm'), onPressed: _submit, child: Text(words.confirm)),
      ],
    );
  }
}
