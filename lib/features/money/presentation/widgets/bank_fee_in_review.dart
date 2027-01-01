// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fee the bank kept of a card payout, in the review of money in: the tick with the difference, its category, the
// fee that stands on the movement, and the way to take it back.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../application/bank_import_commands.dart';
import '../../application/bank_kept_fee.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_split_plan.dart';
import '../../domain/expense_category.dart';
import '../../providers/expense_category_providers.dart';
import '../../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import '../bank_labels.dart' show bankEntryName;
import '../expense_category_names.dart';
import 'bank_review_sending.dart';

/// The part of a review that books the fee of the bank before the invoices, says when only the fee went through, and
/// takes it back.
mixin BankReviewFee<W extends ConsumerStatefulWidget> on ConsumerState<W>, BankReviewSending<W> {
  /// The movement as the review stands on it, and the plan over it.
  StoredBankLine get line;
  BankSplitPlan get plan;
  set plan(BankSplitPlan next);

  BankImportCommands get commands;

  /// The movement as it is now.
  Future<StoredBankLine?> readLine();

  /// Goes on from [now], the movement read last, with [next] over it.
  void standOn(StoredBankLine now, BankSplitPlan next);

  late final _fee = BankKeptFee(bank: commands, readLine: readLine);

  /// The category the person chose; before that the one of the bank's charges stands.
  String? _categoryId;

  /// The server said that a second person must approve the fee.
  bool _needsSecond = false;

  /// The fee that is being taken back.
  String? _goesBack;

  /// The business whose costs the fee is one of; null while it is read.
  String? get _workspaceId => ref.watch(currentWorkspaceProvider).value?.id;

  /// The categories as last read, without the retired ones; none until they are read.
  List<ExpenseCategory> get _categories => switch (_workspaceId) {
    null => const [],
    final id => activeExpenseCategories(ref.watch(expenseCategoriesProvider(id)).value ?? const []), // empty-ok: a failed read is said under the tick
  };

  /// The category of the fee: the chosen one, else the bank's charges while the business uses that one.
  ExpenseCategory? get _category => _categories
      .where((c) => _categoryId == null ? c.code == BuiltInExpenseCategory.bankCharges : c.id == _categoryId)
      .firstOrNull;

  /// The category the review showed last: what is sent is what the person read.
  ExpenseCategory? _shown;

  /// The fee on the movement that no payment needs; null when there is none.
  BankLineEntry? get _idleFee => line.booked.entries
      .where((e) => e.kind == BankEntryKind.fee && (line.status == BankLineStatus.open || e.amountCents <= line.leftOnLineCents))
      .lastOrNull;

  /// Whether the fee of the plan can be booked: it has a category, or there is none to book.
  bool get feeIsReady => !plan.takesFee || _category != null;

  /// Whether a fee may stand beside the plan at all, by the rules of the server: money in the business's own currency
  /// that still waits for its end, and all fees together at most what it brought.
  bool get _mayOffer {
    final open = line.status == BankLineStatus.open || line.status == BankLineStatus.recorded;
    return open &&
        !plan.isOfAnother &&
        line.supplierMoney.refunds.isEmpty &&
        line.currency == appFormatOf(context).currencyCode &&
        plan.offeredFeeCents > 0 &&
        line.booked.feeCents + plan.offeredFeeCents <= line.amountCents;
  }

  String _amount(int cents) => appFormatOf(context).moneyIn(line.currency).formatMinor(cents);

  /// Books the fee of the plan, or finds the one whose answer got lost. True once the invoices may be paid; false when
  /// the person has to look first. A refusal propagates.
  Future<bool> settleFee() async {
    _needsSecond = false;
    _fee.changed = false;
    if (!plan.takesFee) {
      if (!_fee.isUnsettled) return true;
      final now = await readLine();
      if (now == null || !_fee.arrivedOn(now)) return true;
      standOn(now, plan.on(now));
      return false;
    }
    final category = _shown;
    if (category == null) return false;
    try {
      final after = await _fee.book(line, cents: plan.feeCents, categoryId: category.id);
      if (after == null) return false;
      standOn(after, plan.on(after));
      return plan.unallocatedCents == 0;
    } on Object catch (e, st) {
      if (bankNeedsSecondPerson(e)) {
        _needsSecond = true;
        // without the tick the same button pays the invoices in part
        plan = plan.withFee(taken: false);
      }
      Error.throwWithStackTrace(e, st);
    }
  }

  /// Takes over what [now], read after a silence, says of the fee: it was booked, or it was taken back.
  void noticeFee(StoredBankLine now) {
    if (_fee.arrivedOn(now)) return standOn(now, plan.on(now));
    if (_goesBack != null && now.booked.entries.every((e) => e.id != _goesBack)) _withoutFee(now);
  }

  /// Goes on from [now], which carries the fee no more.
  void _withoutFee(StoredBankLine now) {
    _goesBack = null;
    standOn(now, plan.on(now).withFee(taken: false));
  }

  /// Takes [fee] back: the invoices were not paid with it.
  Future<void> _takeBack(BankLineEntry fee) async {
    final reason = context.l10n.bankFeeNotPaidReason;
    _needsSecond = false;
    _goesBack = fee.id;
    startWaiting();
    StoredBankLine? now;
    final failure = await guarded('bank fee not taken back', () async => now = await _fee.takeBack(line, fee, reason: reason));
    if (!mounted) return;
    final after = now;
    if (failure != null || after == null) return failed(failure ?? context.l10n.bankReviewNotThere);
    setState(() {
      stopWaiting();
      _withoutFee(after);
    });
  }

  /// Says where the fee stands before anything else: refused, not sent, or booked while the invoices are not paid.
  @override
  void failed(String words) {
    final l10n = context.l10n;
    // the review starts again from the movement of now
    if (_fee.changed) dueChanged = true;
    super.failed(
      _needsSecond
          ? l10n.bankFeeSecondPerson
          : _fee.changed
          ? l10n.bankFeeLineChanged
          : _fee.answered || _idleFee != null
          ? l10n.bankFeeBookedNotPaid(words)
          : words,
    );
  }

  /// The button by what it does: the invoices and the fee, or null when the plan books no fee.
  String? get feeLabel {
    if (!plan.takesFee) return null;
    final category = _category;
    final what = category == null ? context.l10n.bankEndsCost : expenseCategoryName(context.l10n, category);
    return context.l10n.bankFeePay(plan.parts.length, _amount(plan.feeCents), what);
  }

  /// Whether the button says again what it does after a failure, because that is no longer what was sent.
  bool get namesRetry => _needsSecond || _idleFee != null;

  /// The fees that stand on the movement, for the sentence the page says at the end.
  List<String> bookedFees() => [
    for (final e in line.booked.entries)
      if (e.kind == BankEntryKind.fee) '${bankEntryName(context.l10n, e, moneyIn: true)} ${_amount(e.amountCents)}',
  ];

  /// Under the invoices: the fee that stands with its way back, and the tick for the difference with its category.
  List<Widget> feeParts({required bool enabled}) {
    final l10n = context.l10n;
    final idle = _idleFee;
    _shown = plan.takesFee ? _category : null;
    return [
      for (final e in line.booked.entries)
        if (e.kind == BankEntryKind.fee)
          Text('${bankEntryName(l10n, e, moneyIn: true)} · ${_amount(e.amountCents)}', key: ValueKey('bank-review-fee-${e.id}')),
      if (idle != null)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('bank-review-fee-back'),
            onPressed: enabled ? () => unawaited(_takeBack(idle)) : null,
            child: Text(l10n.bankFeeTakeBack),
          ),
        ),
      if (plan.takesFee || _mayOffer)
        CheckboxListTile(
          key: const ValueKey('bank-review-fee'),
          contentPadding: EdgeInsets.zero,
          value: plan.takesFee,
          onChanged: enabled ? (taken) => _tick(taken: taken ?? false) : null,
          title: Text(l10n.bankFeeKept(_amount(plan.takesFee ? plan.feeCents : plan.offeredFeeCents))),
        ),
      if (plan.takesFee) ..._categoryChoice(enabled: enabled),
    ];
  }

  /// Puts the fee into the plan or takes it out; the amounts of the invoices follow.
  void _tick({required bool taken}) => setState(() {
    _needsSecond = false;
    feeTicked();
    plan = plan.withFee(taken: taken);
  });

  /// Told before the tick changes the amounts: what was typed no longer stands.
  void feeTicked();

  /// The categories to choose from where the bank's charges are not in use; nothing while that one stands.
  List<Widget> _categoryChoice({required bool enabled}) {
    final id = _workspaceId;
    if (id == null) return const [];
    final read = ref.watch(expenseCategoriesProvider(id));
    if (read.hasError && !read.hasValue) {
      return [
        ReadFailureBanner(
          key: const ValueKey('bank-review-fee-categories-failed'),
          error: read.error!,
          onRetry: () => ref.invalidate(expenseCategoriesProvider(id)),
        ),
      ];
    }
    if (!read.hasValue || (_categoryId == null && _category != null)) return const [];
    return [
      AppDropdownField<String>(
        key: const ValueKey('bank-review-fee-category'),
        label: context.l10n.moneyExpenseCategoryLabel,
        value: _category?.id,
        items: [for (final c in _categories) (c.id, expenseCategoryName(context.l10n, c))],
        onChanged: enabled ? (chosen) => setState(() => _categoryId = chosen) : null,
      ),
    ];
  }
}
