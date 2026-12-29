// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — the person's decision on one movement: whether a movement that
// resembles another statement's is a duplicate; which payment reported as
// made a movement out reconciles, and why that reconciliation is undone. Each
// is one choice or one value, a dialog; which invoice money in settles is a
// form, a task (bank_match_task.dart).
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart';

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
      builder: (_) => _BankUndoDialog(ask),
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
    this.part,
    this.ofSpread = false,
  });

  /// The [part] is of a movement several customers share: its money is then free for any of them.
  final bool ofSpread;

  /// Money in: the words are those of a match, not of a reconciliation.
  final bool ofMatch;

  /// The words of a customer's payment taken back.
  final bool takeBack;

  /// The movement paid a bill: its payment may be reversed too.
  final bool offerBillReversal;

  /// The words of a movement reopened.
  final bool reopen;

  /// The words of a link undone.
  final BankLinkUndo? link;

  /// The payments of a movement that carries several: one is picked.
  final ({List<BankLinePayment> payments, String currency})? several;

  /// What the movement paid on one of its invoices, undone alone: the
  /// invoice's number and the amount as it is shown.
  final ({String number, String amount})? part;
}

/// BK1 -- the undo of a link: a movement detached from a declared payment
/// (#5213), a refund's movement reopened (#5204), a supplier's refund or cash of a till taken back.
enum BankLinkUndo { detach, refund, supplierRefund, tillDeposit }

class _BankUndoDialog extends StatefulWidget {
  const _BankUndoDialog(this.ask);

  final BankUndoAsk ask;

  @override
  State<_BankUndoDialog> createState() => _BankUndoDialogState();
}

class _BankUndoDialogState extends State<_BankUndoDialog> {
  final _reason = TextEditingController();
  String? _error;
  bool _reverseBill = false;

  List<BankLinePayment> get _payments => widget.ask.several?.payments ?? const [];

  /// #5202 -- the payment undone, when the movement carries several.
  late String? _payment = _payments.length == 1 ? _payments.single.id : null;

  bool get _several => _payments.length > 1;

  /// Whether the bill's payment may be reversed too: the one picked pays a bill.
  bool get _offersBill => _several
      ? _payments.any((p) => p.id == _payment && p.billPayment)
      : widget.ask.offerBillReversal;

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
        () => _error = widget.ask.ofMatch || widget.ask.takeBack || widget.ask.link == BankLinkUndo.detach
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
  ({String title, String body, String confirm}) _words(AppLocalizations l10n) => switch (widget.ask) {
    BankUndoAsk(part: (:final number, :final amount)) => (
      title: l10n.bankUndoPartTitle(amount, number),
      body: widget.ask.ofSpread ? l10n.bankSpreadUndoBody : l10n.bankUndoPartBody,
      confirm: l10n.bankUnmatchConfirm,
    ),
    BankUndoAsk(link: BankLinkUndo.detach) => (
      title: l10n.bankDetachTitle,
      body: l10n.bankDetachBody,
      confirm: l10n.bankDetachConfirm,
    ),
    BankUndoAsk(link: BankLinkUndo.refund) => (
      title: l10n.bankUndoTitle,
      body: l10n.bankUndoRefundBody,
      confirm: l10n.bankUndoConfirm,
    ),
    BankUndoAsk(link: BankLinkUndo.tillDeposit) => (
      title: l10n.bankUndoTitle,
      body: l10n.bankUndoTillDepositBody,
      confirm: l10n.bankUndoConfirm,
    ),
    BankUndoAsk(link: BankLinkUndo.supplierRefund) => (
      title: l10n.bankUndoTitle,
      body: l10n.bankUndoSupplierRefundBody,
      confirm: l10n.bankUndoConfirm,
    ),
    BankUndoAsk(reopen: true) => (
      title: l10n.bankReopenTitle,
      body: l10n.bankReopenBody,
      confirm: l10n.bankReopenConfirm,
    ),
    BankUndoAsk(takeBack: true) => (
      title: l10n.bankTakeBackTitle,
      body: l10n.bankTakeBackBody,
      confirm: l10n.bankRecordedTakeBack,
    ),
    BankUndoAsk(ofMatch: true) => (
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
                    for (final p in _payments)
                      RadioListTile<String>(
                        key: ValueKey('bank-undo-payment-${p.id}'),
                        value: p.id,
                        contentPadding: EdgeInsets.zero,
                        title: Text([p.payee, if (p.reference.isNotEmpty) p.reference].join(' · ')),
                        subtitle: Text(appFormatOf(context).moneyIn(widget.ask.several!.currency).formatMinor(p.amountCents)),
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
