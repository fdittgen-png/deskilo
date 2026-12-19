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

/// What a movement out becomes: a payment reported as made it reconciles
/// ([paymentId]), or #5136 L5 an open bill it pays ([bill]), or L8 set aside,
/// or BK1 (#5204) the refund paid on a credit note ([refund]).
typedef BankOutChoice = ({String? paymentId, BillCandidate? bill, bool setAside, RefundCandidate? refund});

/// What a movement out reconciles or pays; null when nothing is chosen.
Future<BankOutChoice?> showBankOutDialog(BuildContext context, StoredBankLine line) => showAppDialog<BankOutChoice>(
  context: context,
  builder: (_) => _BankOutDialog(line: line),
);

class _BankOutDialog extends StatefulWidget {
  const _BankOutDialog({required this.line});

  final StoredBankLine line;

  @override
  State<_BankOutDialog> createState() => _BankOutDialogState();
}

class _BankOutDialogState extends State<_BankOutDialog> {
  late final _suggested = suggestedBill(
    widget.line.billCandidates,
    amountCents: widget.line.amountCents,
    counterpartyName: widget.line.counterpartyName,
  );

  /// `p:<payment id>`, `b:<bill id>` or `r:<credit note id>`: one choice across the lists.
  late String? _id = switch ((widget.line.outgoingCandidates, _suggested)) {
    _ when widget.line.refundCandidates.isNotEmpty => null,
    ([final only], _) when widget.line.billCandidates.isEmpty => 'p:${only.id}',
    ([], final s?) => 'b:${s.bill.obligationId}',
    _ => null,
  };

  BankOutChoice? get _choice {
    final id = _id;
    if (id == null) return null;
    final bill = widget.line.billCandidates.where((b) => 'b:${b.obligationId}' == id).firstOrNull;
    final refund = widget.line.refundCandidates.where((r) => 'r:${r.invoiceId}' == id).firstOrNull;
    return (
      paymentId: bill == null && refund == null ? id.substring(2) : null,
      bill: bill,
      setAside: false,
      refund: refund,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(widget.line.currency);
    final day = appFormatOf(context).dates(DateShape.date);
    final candidates = widget.line.outgoingCandidates;
    final bills = widget.line.billCandidates;
    final refunds = widget.line.refundCandidates;
    final style = Theme.of(context).textTheme.titleSmall;
    String billLine(BillCandidate b) {
      final due = b.dueOn;
      final what = [
        if (b.reference.isNotEmpty) b.reference,
        if (due != null) l10n.bankOutBillDue(day.format(due)),
        if (_suggested?.bill == b) bankBillBasisLabel(l10n, _suggested!.basis),
      ].join(' · ');
      return l10n.bankOutBillLeft(what, money.formatMinor(b.remainingCents));
    }

    return AlertDialog(
      title: Text(l10n.bankOutTitle),
      content: SingleChildScrollView(
        child: candidates.isEmpty && bills.isEmpty && refunds.isEmpty
            ? Text(l10n.bankOutNone, key: const ValueKey('bank-out-none'))
            : RadioGroup<String>(
                key: const ValueKey('bank-out-group'),
                groupValue: _id,
                onChanged: (v) => setState(() => _id = v),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (candidates.isNotEmpty && (bills.isNotEmpty || refunds.isNotEmpty))
                      Text(l10n.bankOutPaymentsHeading, style: style),
                    for (final c in candidates)
                      RadioListTile<String>(
                        key: ValueKey('bank-out-${c.id}'),
                        value: 'p:${c.id}',
                        contentPadding: EdgeInsets.zero,
                        title: Text('${c.payee} · ${money.formatMinor(c.amountCents)}'),
                        subtitle: Text(
                          c.reference.isEmpty ? day.format(c.paidOn) : '${day.format(c.paidOn)} · ${c.reference}',
                        ),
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
                        subtitle: Text(
                          l10n.bankOutRefundLine(r.number, r.refundedOn == null ? '' : day.format(r.refundedOn!)),
                        ),
                      ),
                  ],
                ),
              ),
      ),
      actions: [
        // #5136 L8 -- a fee, a tax, a transfer between own accounts: set aside, with no payment.
        TextButton(
          key: const ValueKey('bank-out-set-aside'),
          onPressed: () =>
              Navigator.of(context).pop<BankOutChoice>((paymentId: null, bill: null, setAside: true, refund: null)),
          child: Text(l10n.bankSetAsideAction),
        ),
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

/// Why a decision is undone, and #5136 L5 whether the payment of the bill
/// the movement paid is reversed too.
typedef BankUndoChoice = ({String reason, bool reverseBill});

/// Why the reconciliation of a movement out is undone (or, with [ofMatch],
/// the match of a movement in; with [takeBack], a customer's payment taken
/// back; #5136 with [reopen], a payout's arrival or a movement set aside
/// reopened; BK1 with [link], a movement detached from a declared payment or
/// a refund's movement reopened); [offerBillReversal] offers to
/// reverse the bill's payment too. Null when the person keeps it.
Future<BankUndoChoice?> showBankUndoDialog(
  BuildContext context, {
  bool ofMatch = false,
  bool takeBack = false,
  bool offerBillReversal = false,
  bool reopen = false,
  BankLinkUndo? link,
}) => showAppDialog<BankUndoChoice>(
  context: context,
  builder: (_) => _BankUndoDialog(
    ofMatch: ofMatch,
    takeBack: takeBack,
    offerBillReversal: offerBillReversal,
    reopen: reopen,
    link: link,
  ),
);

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
  });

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
    Navigator.of(context).pop<BankUndoChoice>((reason: reason, reverseBill: _reverseBill));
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
            if (widget.offerBillReversal)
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
