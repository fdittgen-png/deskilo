// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Not an invoice": every other end of a bank movement on one page. What is
// left of it is booked here with one button, as a cost for money out and as
// an income for money in; below stand the ends that ask something else, first
// of them the owner's own money. The
// note is typed once and goes along to whichever end is chosen.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/bank_import_commands.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/expense_category.dart';
import '../../providers/expense_category_providers.dart';
import '../../providers/money_providers.dart' show vatRatesInForceProvider;
import '../bank_labels.dart' show bankLastTimeName, bankOwnMoneyName;
import '../expense_category_names.dart';
import 'bank_invoice_list.dart' show BankMovementFacts;
import 'bank_last_time.dart';
import 'bank_line_close_dialogs.dart';
import 'bank_own_money.dart';
import 'bank_recorded_payments_page.dart';
import 'bank_review_sending.dart';
import 'bank_till_cards_page.dart';

/// Where a movement goes on from its ends: a customer's payment, a provider's payout, a payment out that came back, cash of
/// a till, a supplier's bill, the invoices of the business, or set aside.
enum BankEnd { payment, payout, returned, tillDeposit, recordBill, invoices, setAside }

/// The [end] chosen; for a movement set aside also what it is.
typedef BankEndChoice = ({BankEnd end, BankSetAsideChoice? aside});

/// What an equal movement ended as [last] time; [pressed]: the person took it on the movement already, so it is sent at
/// once and the page of the ends stays only for what the server says against it.
typedef BankEndBefore = ({BankLastTime last, bool pressed});

/// Opens the ends of [line] that are no invoice, as a task. [business]: whose it is, and whether the person may record a
/// supplier's bill there.
/// [before]: the end of an equal movement, offered on top.
/// Null when the person left, or when what is left of the movement was booked here.
Future<BankEndChoice?> showBankLineEnds(
  BuildContext context, {
  required StoredBankLine line,
  required BankImportCommands commands,
  required BankReviewPage page,
  required ({String workspaceId, bool canRecordBill}) business,
  BankEndBefore? before,
}) => showTask<BankEndChoice>(
  context,
  size: TaskSize.beside,
  builder: (_) => _BankLineEnds(
    line: line,
    commands: commands,
    page: page,
    business: business,
    before: before,
  ),
);

/// The page of [showBankLineEnds].
class _BankLineEnds extends ConsumerStatefulWidget {
  const _BankLineEnds({
    required this.line,
    required this.commands,
    required this.page,
    required this.business,
    required this.before,
  });

  final StoredBankLine line;
  final BankImportCommands commands;
  final BankReviewPage page;
  final ({String workspaceId, bool canRecordBill}) business;
  final BankEndBefore? before;

  @override
  ConsumerState<_BankLineEnds> createState() => _BankLineEndsState();
}

class _BankLineEndsState extends ConsumerState<_BankLineEnds> with BankReviewSending<_BankLineEnds> {
  final _note = TextEditingController();

  /// One request id per content: the same entry sent again is booked once.
  final _requestIds = <String, String>{};

  /// The category the person chose; before that the one of the bank's charges stands.
  String? _categoryId;

  /// The rate the cost is booked with; none is what stands first.
  String? _rateId;

  /// The movement is booked as own money, as an equal one was last time.
  bool _own = false;

  /// The server said that a second person must approve this cost.
  bool _needsSecond = false;

  StoredBankLine get _line => widget.line;
  bool get _isCost => !_line.isMoneyIn;

  /// Nothing took any of the movement yet: only then may it become something else as a whole.
  bool get _isWhole => _line.payments.isEmpty && _line.allocations.isEmpty && _line.booked.entries.isEmpty && !_line.tillMoney.carries;

  /// The categories a cost may be filed under; none until they are read.
  List<ExpenseCategory> get _categories =>
      activeExpenseCategories(ref.watch(expenseCategoriesProvider(widget.business.workspaceId)).value ?? const []); // empty-ok: a failed read is said above the button

  /// The category of the entry: the chosen one, else the bank's charges while the business uses that one.
  ExpenseCategory? get _category => _categories
      .where((c) => _categoryId == null ? c.code == BuiltInExpenseCategory.bankCharges : c.id == _categoryId)
      .firstOrNull;

  /// What is left of the movement, always more than nothing.
  int get _leftCents => switch (_line) {
    _ when _isCost => _line.leftCents,
    _ when _line.tillMoney.carries => _line.leftBesideTillCents,
    _ => _isWhole ? _line.amountCents : _line.leftOnLineCents,
  };

  @override
  BankReviewPage get page => widget.page;

  @override
  void initState() {
    super.initState();
    if (widget.before?.pressed ?? false) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _repeat() : null);
  }

  /// Ends the movement as an equal one ended last time: a cost under its category and without VAT, an income, own money, or
  /// set aside.
  void _repeat() {
    final last = widget.before?.last;
    if (last == null || sending != BankSending.no) return;
    if (last.setAside case final kind?) return _leave(BankEnd.setAside, aside: (kind: kind, note: _note.text.trim()));
    _change(() {
      _categoryId = last.categoryId;
      _rateId = null;
      _own = last.kind == BankEntryKind.own;
    });
    unawaited(send());
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  /// What the entry is called: its category, interest and other income, or own money.
  String get _name {
    final l10n = context.l10n;
    if (_own) return bankOwnMoneyName(l10n, moneyIn: _line.isMoneyIn);
    if (!_isCost) return l10n.bankEntryIncome;
    final (category, last) = (_category, widget.before?.last);
    if (category != null) return expenseCategoryName(l10n, category);
    // Pressed on the movement, it is sent before the categories are read.
    return last != null && _categoryId != null && _categoryId == last.categoryId ? bankLastTimeName(l10n, last, moneyIn: _line.isMoneyIn) : l10n.bankEndsCost;
  }

  @override
  Future<BankLineStatus?> book() async {
    final (category, note) = (_isCost && !_own ? _categoryId ?? _category?.id : null, _note.text.trim());
    if (_own) {
      return widget.commands.ownMoney.book(_line, note: note, requestId: _requestIds.putIfAbsent('own $note', newRequestId));
    }
    try {
      return await widget.commands.book(
        _line,
        categoryId: category,
        vatRateId: _isCost ? _rateId : null,
        note: note,
        requestId: _requestIds.putIfAbsent('$category $_rateId $note', newRequestId),
      );
    } on Object catch (e, st) {
      _needsSecond = bankNeedsSecondPerson(e);
      Error.throwWithStackTrace(e, st);
    }
  }

  @override
  Future<BankLineStatus?> bookedStatus() async {
    final work = await widget.page.readAgain();
    final now = work.items.where((i) => i.line.id == _line.id).firstOrNull?.line;
    final before = {for (final e in _line.booked.entries) e.id};
    return now != null && now.booked.entries.any((e) => !before.contains(e.id)) ? now.status : null;
  }

  @override
  String bookedText({required bool waits}) => context.l10n.bankLineBookedAs(_name);

  /// Leaves for [end].
  void _leave(BankEnd end, {BankSetAsideChoice? aside}) =>
      Navigator.of(context).pop<BankEndChoice>((end: end, aside: aside));

  /// Asks what the movement set aside is, over this page: whoever cancels is back here with the note as it reads now.
  Future<void> _setAside() async {
    final aside = await showBankSetAsideDialog(context, note: _note);
    if (aside != null && mounted) _leave(BankEnd.setAside, aside: aside);
  }

  /// Opens the card sales of the tills over this page.
  Future<void> _tillCards() =>
      _over((page) => showBankTillCards(context, line: _line, commands: widget.commands.tillDeposits.cards, page: page));

  /// Opens the payments recorded by hand over this page.
  Future<void> _recorded() =>
      _over((page) => showBankRecordedPayments(context, line: _line, commands: widget.commands.tillDeposits.recorded, page: page));

  /// Opens the page of own money over this one, with the note as it reads now.
  Future<void> _ownMoney() => _over(
    (page) => showBankOwnMoney(
      context,
      line: _line,
      cents: _leftCents,
      commands: widget.commands.ownMoney,
      page: page,
      said: _note.text,
    ),
  );

  /// Shows another end over this page: whoever leaves it is back here, whoever booked there is done.
  Future<void> _over(Future<bool?> Function(BankReviewPage page) show) async {
    var done = false;
    final page = BankReviewPage(
      open: widget.page.open,
      readAgain: widget.page.readAgain,
      onSettled: (said) {
        done = true;
        widget.page.onSettled(said);
      },
      listBeside: widget.page.listBeside,
      answerWait: widget.page.answerWait,
    );
    await show(page);
    if (done && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final idle = sending == BankSending.no;
    return TaskChoice(
      title: l10n.bankNotInvoice,
      content: Column(
        key: const ValueKey('bank-ends'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BankMovementFacts(line: _line),
          const FormGap(),
          if (widget.before?.last case final last? when _isWhole && !_needsSecond) ...[
            BankLastTimeOffer(
              line: _line,
              last: last,
              onRepeat: idle ? _repeat : null,
              buttonKey: const ValueKey('bank-ends-last-time'),
            ),
            const FormGap(),
          ],
          Text(_isCost ? l10n.bankEndsCost : l10n.bankEntryIncome, style: Theme.of(context).textTheme.titleSmall),
          const FormGap.small(),
          ..._isCost ? _costFields(enabled: idle) : _incomeWords(enabled: idle),
          const FormGap.small(),
          AppTextField(
            key: const ValueKey('bank-ends-note'),
            controller: _note,
            label: l10n.bankSetAsideNoteLabel,
            maxLines: 2,
            maxLength: bankSetAsideNoteWidth,
            enabled: idle,
          ),
          if (_needsSecond)
            Semantics(
              liveRegion: true,
              child: Text(l10n.bankEndsSecondPerson, key: const ValueKey('bank-ends-second-person')),
            )
          else
            ...sendingNotes(),
          ..._otherEnds(enabled: idle),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('bank-ends-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(l10n.commonCancel),
        ),
        ?_mainButton(),
      ],
    );
  }

  /// The category and the rate of a cost; changing either asks the server anew.
  List<Widget> _costFields({required bool enabled}) {
    final l10n = context.l10n;
    final categories = ref.watch(expenseCategoriesProvider(widget.business.workspaceId));
    final rates = ref.watch(vatRatesInForceProvider).value ?? const <VatRate>[]; // empty-ok: without rates a cost is booked without VAT
    if (categories.hasError && !categories.hasValue) {
      return [
        ReadFailureBanner(
          key: const ValueKey('bank-ends-categories-failed'),
          error: categories.error!,
          onRetry: () => ref.invalidate(expenseCategoriesProvider(widget.business.workspaceId)),
        ),
      ];
    }
    return [
      AppDropdownField<String>(
        key: const ValueKey('bank-ends-category'),
        label: l10n.moneyExpenseCategoryLabel,
        value: _category?.id,
        items: [for (final c in _categories) (c.id, expenseCategoryName(l10n, c))],
        onChanged: enabled ? (id) => _change(() => _categoryId = id) : null,
      ),
      if (rates.isNotEmpty) ...[
        const FormGap.small(),
        AppDropdownField<String>(
          key: const ValueKey('bank-ends-vat'),
          label: l10n.settingGroupVat,
          value: _rateId ?? '',
          items: [
            ('', l10n.expenseVatNone),
            for (final r in rates) (r.id, '${r.label} · ${appFormatOf(context).ratePercent(r.percent)}'),
          ],
          onChanged: enabled ? (id) => _change(() => _rateId = id == null || id.isEmpty ? null : id) : null,
        ),
      ],
    ];
  }

  /// Takes a changed choice; what the server said about the one before is no longer true.
  void _change(VoidCallback change) => setState(() {
    _own = false;
    change();
    _needsSecond = false;
    problem = null;
  });

  /// That an income with VAT is an invoice, and the way there.
  List<Widget> _incomeWords({required bool enabled}) => [
    Text(context.l10n.bankEndsIncomeVat),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        key: const ValueKey('bank-ends-invoices'),
        onPressed: enabled ? () => _leave(BankEnd.invoices) : null,
        child: Text(context.l10n.bankRecordedOpenInvoices),
      ),
    ),
  ];

  /// The ends that ask something else, each where it applies: own money for whatever is left, card sales beside cash of a
  /// till too, the others for a whole movement.
  List<Widget> _otherEnds({required bool enabled}) {
    final cards = _line.tillMoney.cards.candidates.isNotEmpty;
    final l10n = context.l10n;
    Widget end(String key, String label, VoidCallback act) => OutlinedButton(
      key: ValueKey(key),
      onPressed: enabled ? act : null,
      child: Text(label, textAlign: TextAlign.center),
    );
    return [
      const FormGap(),
      Text(l10n.bankEndsOther, style: Theme.of(context).textTheme.titleSmall),
      Wrap(
        spacing: AppSpacing.sm,
        children: [
          end('bank-match-own-money', bankOwnMoneyName(l10n, moneyIn: _line.isMoneyIn), () => unawaited(_ownMoney())),
          if (_isWhole && _line.isMoneyIn) end('bank-match-as-payment', l10n.bankMatchAsPayment, () => _leave(BankEnd.payment)),
          if (_isWhole && _line.isMoneyIn && _line.payoutCandidates.isNotEmpty)
            end('bank-match-as-payout', l10n.bankMatchAsPayout, () => _leave(BankEnd.payout)),
          if (_isWhole && _line.tillMoney.recorded.candidates.isNotEmpty)
            end('bank-match-as-recorded', l10n.bankServicePayoutTitle, () => unawaited(_recorded())),
          if (_isWhole && _line.returnCandidates.isNotEmpty)
            end('bank-match-as-return', l10n.bankServicePayoutReturned, () => _leave(BankEnd.returned)),
          if (cards) end('bank-match-as-till-cards', l10n.bankTillCardsTitle, () => unawaited(_tillCards())),
          if (_isWhole && _line.tillMoney.candidates.isNotEmpty)
            end('bank-match-as-till-deposit', l10n.bankMatchAsTillDeposit, () => _leave(BankEnd.tillDeposit)),
          if (_isWhole) end('bank-match-set-aside', l10n.bankSetAsideAction, () => unawaited(_setAside())),
        ],
      ),
    ];
  }

  /// Books what is left, by its amount and name. Once a second person is needed: the bill, which can wait for one, or
  /// nothing for whoever may not record bills.
  Widget? _mainButton() {
    final l10n = context.l10n;
    if (_needsSecond) {
      if (!widget.business.canRecordBill) return null;
      return FilledButton(
        key: const ValueKey('bank-ends-record-bill'),
        onPressed: () => _leave(BankEnd.recordBill),
        child: Text(l10n.bankOutRecordBill),
      );
    }
    final amount = appFormatOf(context).moneyIn(_line.currency).formatMinor(_leftCents);
    return sendingButton(
      key: 'bank-ends-book',
      label: l10n.bankEndsBook(amount, _name),
      act: _isCost && _categoryId == null && _category == null ? null : () => unawaited(send()),
    );
  }
}
