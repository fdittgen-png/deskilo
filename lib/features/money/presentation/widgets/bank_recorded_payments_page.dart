// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money in that a payment service paid out for payments recorded by hand: the
// person chooses the payments, says what the missing part is, and the movement
// is explained. A movement that is shows its payments and the fee, and takes
// them back with a reason.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/help/help_anchors_money.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/bank_recorded_payment_commands.dart';
import '../../domain/bank/bank_match.dart' show BankWorkItem;
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart' show BankColumnWidths;
import '../bank_labels.dart' show bankFeeBillName, bankRecordedPaymentName;
import 'bank_invoice_list.dart' show BankMovementFacts;
import 'bank_review_sending.dart';

/// The payments proposed for the movement of [item]: none where its text or its amount names an open invoice, which is
/// asked about first.
List<RecordedPayment> bankProposedPayments(BankWorkItem item) =>
    item.suggestions.isEmpty ? item.line.tillMoney.recorded.proposedFor(item.line.amountCents) : const [];

/// Opens the payments recorded by hand of the movement of [item] where they come first: it holds some already, one
/// choice of them explains it, or the [person] asked for them beside the movement (wanted) and chose nothing else there
/// (elsewhere). At the desk that choice is offered beside it, so nothing is asked twice. Answers whether the movement was
/// dealt with here; not when the person decides otherwise.
Future<bool> askedBankRecordedPayments(
  BuildContext context,
  BankWorkItem item, {
  required BankRecordedPaymentCommands commands,
  required BankReviewPage page,
  required ({bool canMatch, bool wanted, bool elsewhere}) person,
}) async {
  final carries = item.line.tillMoney.recorded.carries;
  final fits = !page.listBeside && !person.elsewhere && person.canMatch && bankProposedPayments(item).isNotEmpty;
  if (!carries && !person.wanted && !fits) return false;
  return await showBankRecordedPayments(context, line: item.line, commands: commands, page: page, offerOthers: !person.wanted) != true;
}

/// Opens the page of the payments recorded by hand of [line]. True: the person decides otherwise; null: they closed it, or
/// it is done.
Future<bool?> showBankRecordedPayments(
  BuildContext context, {
  required StoredBankLine line,
  required BankRecordedPaymentCommands commands,
  required BankReviewPage page,
  bool offerOthers = false,
}) => showTask<bool>(
  context,
  size: TaskSize.beside,
  builder: (_) => _BankRecordedPayments(line: line, commands: commands, page: page, offerOthers: offerOthers),
);

/// The page of [showBankRecordedPayments].
class _BankRecordedPayments extends StatefulWidget {
  const _BankRecordedPayments({required this.line, required this.commands, required this.page, required this.offerOthers});

  final StoredBankLine line;
  final BankRecordedPaymentCommands commands;
  final BankReviewPage page;
  final bool offerOthers;

  @override
  State<_BankRecordedPayments> createState() => _BankRecordedPaymentsState();
}

class _BankRecordedPaymentsState extends State<_BankRecordedPayments> with BankReviewSending<_BankRecordedPayments> {
  /// What stands for "the fee is booked now" among the bills it may be in already.
  static const _bookNow = '';

  /// The movement as it was read last.
  late StoredBankLine _line = widget.line;

  /// The payments of the one choice that explains it, chosen already.
  late final Set<String> _fits = {for (final p in _recorded.proposedFor(_line.amountCents)) p.id};
  late final Set<String> _chosen = {..._fits};
  final _reason = TextEditingController();

  /// One request id per content: the same decision sent again is saved once.
  final _requestIds = <String, String>{};

  /// Where the fee stands: [_bookNow], or the bill it is in; null until the person says so.
  String? _fee;

  /// What is wrong with the reason; null when nothing is.
  String? _reasonError;

  BankRecordedPayments get _recorded => _line.tillMoney.recorded;

  /// Whether the movement holds payments: then this page only takes them back.
  late final bool _undoes = _recorded.carries;

  List<RecordedPayment> get _payments => [for (final p in _recorded.candidates) if (_chosen.contains(p.id)) p];

  /// What the chosen payments hold beyond the movement; below zero when the movement brought more.
  int get _shortCents => BankRecordedPayments.totalCents(_payments) - _line.amountCents;

  @override
  BankReviewPage get page => widget.page;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// Takes a changed choice; what was said about the one before is no longer true.
  void _change(VoidCallback change) => setState(() {
    change();
    problem = null;
  });

  @override
  Future<BankLineStatus?> book() async {
    if (_undoes) {
      final reason = _reason.text.trim();
      return widget.commands.undo(_line, reason: reason, requestId: _requestIds.putIfAbsent(reason, newRequestId));
    }
    final (payments, short, fee) = (_payments, _shortCents, _fee);
    final content = '${[for (final p in payments) p.id].join(' ')} $short $fee';
    try {
      return await widget.commands.match(
        _line,
        payments: payments,
        feeCents: short > 0 && fee == _bookNow ? short : null,
        feeBillId: short > 0 && fee != _bookNow ? fee : null,
        requestId: _requestIds.putIfAbsent(content, newRequestId),
      );
    } on Object catch (e, st) {
      await _readPaymentsAgain();
      Error.throwWithStackTrace(e, st);
    }
  }

  /// Shows the payments as they are now, after a refusal: one that another movement holds is gone. A movement that holds
  /// them now was saved although its answer was lost, so the choice stays and the same request goes again.
  Future<void> _readPaymentsAgain() async {
    // when this fails too, the refusal itself is what the person reads
    await guarded('the payments recorded by hand were not read again', () async {
      final line = await _lineNow();
      if (line == null || line.tillMoney.recorded.carries || !mounted) return;
      final open = {for (final p in line.tillMoney.recorded.candidates) p.id};
      final before = _shortCents;
      _chosen.removeWhere((id) => !open.contains(id));
      _fits.clear();
      _line = line;
      if (_shortCents != before || !_recorded.billsFor(_shortCents).any((b) => b.purchaseId == _fee)) _fee = null;
    });
  }

  /// The movement read again; null when the list no longer has it.
  Future<StoredBankLine?> _lineNow() async {
    final work = await widget.page.readAgain();
    return work.items.where((i) => i.line.id == _line.id).firstOrNull?.line;
  }

  @override
  Future<BankLineStatus?> bookedStatus() async {
    final now = await _lineNow();
    return now != null && now.tillMoney.recorded.carries != _undoes ? now.status : null;
  }

  @override
  String bookedText({required bool waits}) => _undoes ? context.l10n.bankServicePayoutTakenBack : context.l10n.bankServicePayoutMatched;

  /// Sends the taking back, once a reason stands.
  void _takeBack() {
    final missing = _reason.text.trim().isEmpty ? context.l10n.bankUnmatchReasonRequired : null;
    setState(() => _reasonError = missing);
    if (missing == null) unawaited(send());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final amount = format.moneyIn(_line.currency).formatMinor;
    final date = format.dates(DateShape.date).format;
    final idle = sending == BankSending.no;
    return TaskChoice(
      title: l10n.bankServicePayoutTitle,
      help: HelpDot(l10n.helpTopicPayouts, anchor: MoneyHelpAnchor.moneyBankPayouts),
      content: Column(
        key: const ValueKey('bank-recorded'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BankMovementFacts(line: _line),
          const FormGap(),
          if (_undoes) ..._held(amount, date, enabled: idle) else ..._choice(amount, date, enabled: idle),
          ...sendingNotes(),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-recorded-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        if (widget.offerOthers && !_undoes)
          TextButton(
            key: const ValueKey('bank-recorded-else'),
            onPressed: idle ? () => Navigator.of(context).pop(true) : null,
            child: Text(l10n.bankPairElse),
          ),
        if (_undoes)
          sendingButton(key: 'bank-recorded-take-back', label: l10n.bankTillCardsTakeBack, act: _takeBack)
        else
          sendingButton(
            key: 'bank-recorded-match',
            label: l10n.bankServicePayoutMatch,
            act: _payments.isEmpty || _shortCents < 0 || (_shortCents > 0 && _fee == null) ? null : () => unawaited(send()),
          ),
      ],
    );
  }

  /// The payments with a tick each, their sum beside the movement, and what the missing part is.
  List<Widget> _choice(String Function(int cents) amount, String Function(DateTime day) date, {required bool enabled}) {
    final l10n = context.l10n;
    final short = _shortCents;
    return [
      Text(l10n.bankServicePayoutBody),
      if (_fits.isNotEmpty) Text(l10n.bankServicePayoutFits, key: const ValueKey('bank-recorded-fits')),
      for (final p in _recorded.candidates)
        AppCheckbox(
          key: ValueKey('bank-recorded-payment-${p.id}'),
          value: _chosen.contains(p.id),
          title: '${bankRecordedPaymentName(l10n, p, date)} · ${amount(p.cents)}',
          onChanged: enabled
              ? (on) => _change(() {
                  on ? _chosen.add(p.id) : _chosen.remove(p.id);
                  // what the missing part is was said of another sum
                  _fee = null;
                })
              : null,
        ),
      const FormGap.small(),
      Text(
        l10n.bankTillCardsSum(amount(BankRecordedPayments.totalCents(_payments)), amount(_line.amountCents)),
        key: const ValueKey('bank-recorded-sum'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      if (_payments.isNotEmpty && short < 0) Text(l10n.bankServicePayoutOver(amount(-short)), key: const ValueKey('bank-recorded-over')),
      if (_payments.isNotEmpty && short > 0) ..._feeQuestion(short, amount, date, enabled: enabled),
      const FormGap.small(),
    ];
  }

  /// What the missing [cents] are: one tick for the fee; where a paid bill for bank charges could hold it already, the
  /// person says which of both it is, for an equal amount is no proof.
  List<Widget> _feeQuestion(
    int cents,
    String Function(int cents) amount,
    String Function(DateTime day) date, {
    required bool enabled,
  }) {
    final l10n = context.l10n;
    final bills = _recorded.billsFor(cents);
    final book = l10n.bankServicePayoutFee(amount(cents));
    return [
      const FormGap.small(),
      if (bills.isEmpty)
        AppCheckbox(
          key: const ValueKey('bank-recorded-fee'),
          value: _fee == _bookNow,
          title: book,
          onChanged: enabled ? (on) => _change(() => _fee = on ? _bookNow : null) : null,
        )
      else ...[
        Text(l10n.bankServicePayoutFeeTwice(amount(cents)), key: const ValueKey('bank-recorded-fee-twice')),
        AppRadioRows<String?>(
          key: const ValueKey('bank-recorded-fee-where'),
          rows: [
            AppRadioRow(value: _bookNow, key: const ValueKey('bank-recorded-fee'), title: Text(book)),
            for (final b in bills)
              AppRadioRow(
                value: b.purchaseId,
                key: ValueKey('bank-recorded-bill-${b.purchaseId}'),
                title: Text(l10n.bankServicePayoutFeeInBill(bankFeeBillName(b), date(b.day), amount(b.leftCents))),
              ),
          ],
          selected: _fee,
          onSelected: enabled ? (said) => _change(() => _fee = said) : null,
        ),
      ],
    ];
  }

  /// The payments the movement holds, its fee, and the reason for taking them back.
  List<Widget> _held(String Function(int cents) amount, String Function(DateTime day) date, {required bool enabled}) {
    final l10n = context.l10n;
    final bill = _recorded.feeBill;
    return [
      for (final p in _recorded.payments)
        ListTile(
          key: ValueKey('bank-recorded-held-${p.id}'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.check),
          title: Text(bankRecordedPaymentName(l10n, p, date)),
          trailing: Text(amount(p.cents)),
        ),
      if (_line.booked.feeCents > 0 || bill != null)
        ListTile(
          key: const ValueKey('bank-recorded-charge'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.account_balance_outlined),
          title: Text(l10n.bankServicePayoutCharge),
          subtitle: bill == null ? null : Text(bankFeeBillName(bill)),
          trailing: Text(amount(bill?.leftCents ?? _line.booked.feeCents)),
        ),
      const FormGap.small(),
      Text(bill == null ? l10n.bankServicePayoutTakeBackBody : l10n.bankServicePayoutTakeBackBill),
      const FormGap(),
      AppTextField(
        key: const ValueKey('bank-recorded-reason'),
        controller: _reason,
        label: l10n.bankUndoReasonLabel,
        error: _reasonError,
        maxLines: 2,
        maxLength: BankColumnWidths.unreconcileReason,
        enabled: enabled,
      ),
      const FormGap.small(),
    ];
  }
}
