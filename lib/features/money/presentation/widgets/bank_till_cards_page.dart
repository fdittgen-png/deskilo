// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Money in that the bank paid for card sales of the tills: the person chooses
// the days, says what a difference is, and closes them together. A movement
// that did so shows its days and the charge, and takes them back with a reason.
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
import '../../application/bank_till_card_commands.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart' show BankColumnWidths;
import '../bank_labels.dart' show bankCardDayName;
import 'bank_invoice_list.dart' show BankMovementFacts;
import 'bank_review_sending.dart';

/// Opens the card sales of [line] where they come first: it paid some already, its amount fits days exactly, or the
/// [person] asked for them beside the movement (wanted) and chose nothing else there (elsewhere). At the desk the days that fit are offered beside it, so
/// nothing is asked twice. Answers whether the movement was dealt with here; not when the person decides otherwise.
Future<bool> askedBankTillCards(
  BuildContext context,
  StoredBankLine line, {
  required BankTillCardCommands commands,
  required BankReviewPage page,
  required ({bool canMatch, bool wanted, bool elsewhere}) person,
}) async {
  final cards = line.tillMoney.cards;
  final fits = !page.listBeside && !person.elsewhere && person.canMatch && cards.exactly(line.leftBesideTillCents).isNotEmpty;
  if (!cards.carries && !person.wanted && !fits) return false;
  return await showBankTillCards(context, line: line, commands: commands, page: page, offerOthers: !person.wanted) != true;
}

/// Opens the page of the card sales of [line]. True: the person decides otherwise; null: they closed it, or it is done.
Future<bool?> showBankTillCards(
  BuildContext context, {
  required StoredBankLine line,
  required BankTillCardCommands commands,
  required BankReviewPage page,
  bool offerOthers = false,
}) => showTask<bool>(
  context,
  size: TaskSize.beside,
  builder: (_) => _BankTillCards(line: line, commands: commands, page: page, offerOthers: offerOthers),
);

/// What the person said a difference is.
enum _Short { fee, rest }

/// The page of [showBankTillCards].
class _BankTillCards extends StatefulWidget {
  const _BankTillCards({required this.line, required this.commands, required this.page, required this.offerOthers});

  final StoredBankLine line;
  final BankTillCardCommands commands;
  final BankReviewPage page;
  final bool offerOthers;

  @override
  State<_BankTillCards> createState() => _BankTillCardsState();
}

class _BankTillCardsState extends State<_BankTillCards> with BankReviewSending<_BankTillCards> {
  /// The movement as it was read last.
  late StoredBankLine _line = widget.line;

  /// The days that fit exactly, chosen already when there is one such choice.
  late final Set<String> _fits = {for (final d in _cards.exactly(_line.leftBesideTillCents)) d.key};
  late final Set<String> _chosen = {..._fits};
  final _reason = TextEditingController();

  /// One request id per content: the same decision sent again is saved once.
  final _requestIds = <String, String>{};

  /// What the difference is; null until the person says so.
  _Short? _short;

  /// What is wrong with the reason; null when nothing is.
  String? _reasonError;

  BankTillCards get _cards => _line.tillMoney.cards;

  /// Whether the movement paid card sales: then this page only takes them back.
  late final bool _undoes = _cards.carries;

  List<TillCardDay> get _days => [for (final d in _cards.candidates) if (_chosen.contains(d.key)) d];

  /// What the chosen days hold beyond the movement; below zero when the movement brought more.
  int get _shortCents => BankTillCards.totalCents(_days) - _line.leftBesideTillCents;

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
    final (days, short) = (_days, _shortCents == 0 ? null : _short);
    final fee = short == _Short.fee ? _shortCents : null;
    final content = '${[for (final d in days) '${d.key}=${d.cents}'].join(' ')} $fee $short';
    try {
      return await widget.commands.match(
        _line,
        days: days,
        feeCents: fee,
        restOpen: short == _Short.rest,
        requestId: _requestIds.putIfAbsent(content, newRequestId),
      );
    } on Object catch (e, st) {
      await _readDaysAgain();
      Error.throwWithStackTrace(e, st);
    }
  }

  /// Shows the days as they are now, after a refusal: a day somebody closed is gone. A movement that carries them now
  /// was saved although its answer was lost, so the choice stays and the same request goes again. When the sum is
  /// another one now, what was said about the difference was said of the sum before, and is asked again.
  Future<void> _readDaysAgain() async {
    // when this fails too, the refusal itself is what the person reads
    await guarded('the days of card sales were not read again', () async {
      final line = await _lineNow();
      if (line == null || line.tillMoney.cards.carries || !mounted) return;
      final open = {for (final d in line.tillMoney.cards.candidates) d.key: d.cents};
      final before = _shortCents;
      _chosen.removeWhere((key) => !_days.any((d) => d.key == key && open[key] == d.cents));
      _fits.clear();
      _line = line;
      if (_shortCents != before) _short = null;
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
    return now != null && now.tillMoney.cards.carries != _undoes ? now.status : null;
  }

  @override
  String bookedText({required bool waits}) =>
      _undoes ? context.l10n.bankTillCardsTakenBack : context.l10n.bankTillCardsMatched;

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
      title: l10n.bankTillCardsTitle,
      help: HelpDot(l10n.helpTopicCardSales, anchor: MoneyHelpAnchor.moneyBankCards),
      content: Column(
        key: const ValueKey('bank-cards'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BankMovementFacts(line: _line),
          const FormGap(),
          if (_undoes) ..._paid(amount, date, enabled: idle) else ..._choice(amount, date, enabled: idle),
          ...sendingNotes(),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-cards-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        if (widget.offerOthers && !_undoes)
          TextButton(
            key: const ValueKey('bank-cards-else'),
            onPressed: idle ? () => Navigator.of(context).pop(true) : null,
            child: Text(l10n.bankPairElse),
          ),
        if (_undoes)
          sendingButton(key: 'bank-cards-take-back', label: l10n.bankTillCardsTakeBack, act: _takeBack)
        else
          sendingButton(
            key: 'bank-cards-match',
            label: l10n.bankTillCardsMatch,
            act: _days.isEmpty || _shortCents < 0 || (_shortCents > 0 && _short == null) ? null : () => unawaited(send()),
          ),
      ],
    );
  }

  /// The days still open with a tick each, their sum beside the movement, and the question about a difference.
  List<Widget> _choice(String Function(int cents) amount, String Function(DateTime day) date, {required bool enabled}) {
    final l10n = context.l10n;
    final short = _shortCents;
    return [
      Text(l10n.bankTillCardsBody),
      if (_fits.isNotEmpty) Text(l10n.bankTillCardsFits, key: const ValueKey('bank-cards-fits')),
      for (final d in _cards.candidates)
        AppCheckbox(
          key: ValueKey('bank-card-day-${d.key}'),
          value: _chosen.contains(d.key),
          title: [
            bankCardDayName(l10n, d, date),
            amount(d.cents),
            if (d.cents < 0) l10n.bankTillCardsRefunds,
          ].join(' · '),
          onChanged: enabled
              ? (on) => _change(() {
                  on ? _chosen.add(d.key) : _chosen.remove(d.key);
                  // what a difference is was said of another sum
                  _short = null;
                })
              : null,
        ),
      const FormGap.small(),
      Text(
        l10n.bankTillCardsSum(amount(BankTillCards.totalCents(_days)), amount(_line.leftBesideTillCents)),
        key: const ValueKey('bank-cards-sum'),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      if (_days.isNotEmpty && short < 0) Text(l10n.bankTillCardsOver(amount(-short)), key: const ValueKey('bank-cards-over')),
      if (short > 0) ...[
        const FormGap.small(),
        Text(l10n.bankTillCardsShort(amount(short))),
        AppRadioRows<_Short?>(
          key: const ValueKey('bank-cards-difference'),
          rows: [
            AppRadioRow(value: _Short.fee, key: const ValueKey('bank-cards-fee'), title: Text(l10n.bankTillCardsFee(amount(short)))),
            AppRadioRow(value: _Short.rest, key: const ValueKey('bank-cards-rest'), title: Text(l10n.bankTillCardsRest(amount(short)))),
          ],
          selected: _short,
          onSelected: enabled ? (said) => _change(() => _short = said) : null,
        ),
      ],
      const FormGap.small(),
    ];
  }

  /// The days the movement paid, what the bank kept, and the reason for taking them back.
  List<Widget> _paid(String Function(int cents) amount, String Function(DateTime day) date, {required bool enabled}) {
    final l10n = context.l10n;
    return [
      for (final d in _cards.days)
        ListTile(
          key: ValueKey('bank-card-paid-${d.key}'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.check),
          title: Text(bankCardDayName(l10n, d, date)),
          trailing: Text(amount(d.cents)),
        ),
      if (_line.booked.feeCents > 0)
        ListTile(
          key: const ValueKey('bank-cards-charge'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.account_balance_outlined),
          title: Text(l10n.bankTillCardsCharge),
          trailing: Text(amount(_line.booked.feeCents)),
        ),
      const FormGap.small(),
      Text(l10n.bankTillCardsTakeBackBody),
      const FormGap(),
      AppTextField(
        key: const ValueKey('bank-cards-reason'),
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
