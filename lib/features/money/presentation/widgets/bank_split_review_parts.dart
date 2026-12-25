// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the review of a movement in is built of: one invoice with its amount,
// what becomes of the rest, the customers to choose from, and the ends that
// settle no invoice. The review holds the plan; these say what was chosen.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../domain/bank/bank_split_plan.dart';
import '../../domain/bank/bank_split_proposal.dart';

/// What money in becomes when it settles no invoice: a customer's payment with no invoice yet, a provider's payout
/// arrived, or set aside; [takeBack] undoes the payment it already is.
enum BankOtherEnd { payment, payout, setAside, takeBack }

/// What becomes of more money than the one invoice owes.
enum BankRest { credit, creditNote, forced }

/// The ends of money in that settle no invoice; [payout] is offered where a provider's payout may have arrived.
class BankOtherEnds extends StatelessWidget {
  const BankOtherEnds({required this.payout, required this.onChosen, super.key});

  final bool payout;

  /// Leaves the review with the chosen end; null while a decision is sent.
  final ValueChanged<BankOtherEnd>? onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choose = onChosen;
    Widget end(String key, String label, BankOtherEnd other) => OutlinedButton(
      key: ValueKey(key),
      onPressed: choose == null ? null : () => choose(other),
      child: Text(label),
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Wrap(
        spacing: AppSpacing.sm,
        children: [
          end('bank-match-as-payment', l10n.bankMatchAsPayment, BankOtherEnd.payment),
          if (payout) end('bank-match-as-payout', l10n.bankMatchAsPayout, BankOtherEnd.payout),
          end('bank-match-set-aside', l10n.bankSetAsideAction, BankOtherEnd.setAside),
        ],
      ),
    );
  }
}

/// The customers of [groups], each with the numbers of its open invoices.
class BankCustomerChoice extends StatelessWidget {
  const BankCustomerChoice({required this.groups, required this.onChosen, super.key});

  final List<BankCustomerInvoices> groups;

  /// Told the id of the chosen customer.
  final ValueChanged<String> onChosen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final g in groups)
        ListTile(
          key: ValueKey('bank-review-customer-${g.customerId}'),
          title: Text(g.customerName),
          subtitle: Text(g.invoices.map((i) => i.number).join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => onChosen(g.customerId),
        ),
    ],
  );
}

/// One invoice of the plan: whose it is, its equation, its amount, and its removal while others stand.
class BankPlanPartEditor extends StatelessWidget {
  const BankPlanPartEditor({
    required this.part,
    required this.currency,
    required this.controller,
    required this.enabled,
    required this.takesTooMuch,
    required this.onAmount,
    required this.onRemove,
    super.key,
  });

  final BankPlanPart part;
  final String currency;
  final TextEditingController controller;
  final bool enabled;

  /// All parts together take more than the movement has left, and this is the one to correct.
  final bool takesTooMuch;

  /// Told the typed amount in minor units; zero while the text is no amount.
  final ValueChanged<int> onAmount;

  /// Takes the invoice out of the plan; null when it is the only one.
  final VoidCallback? onRemove;

  /// What is wrong with the amount; null when nothing is, or when the field says itself why the text is no amount.
  String? _error(BuildContext context) {
    final read = appFormatOf(context).readAmount(controller.text, currency: currency, allowNegative: false);
    if (read.problem != null) return null;
    final l10n = context.l10n;
    return switch (part.error) {
      BankPartError.notPositive => l10n.expenseInvalidAmount,
      BankPartError.aboveDue => l10n.bankReviewAmountAboveDue,
      null => takesTooMuch ? l10n.bankReviewAmountAboveFree : null,
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String amount(int cents) => format.moneyIn(currency).formatMinor(cents);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('${part.customerName} · ${part.number}', style: Theme.of(context).textTheme.titleSmall),
        Text(l10n.bankReviewEquation(amount(part.openCents), amount(part.appliedCents), amount(math.max(0, part.stillDueCents)))),
        const FormGap.small(),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppAmountField(
                key: ValueKey('bank-review-amount-${part.invoiceId}'),
                controller: controller,
                label: l10n.bankReviewAmount(part.number),
                currency: currency,
                allowNegative: false,
                enabled: enabled,
                showProblem: true,
                error: _error(context),
                onChanged: (text) => onAmount(format.readAmount(text, currency: currency, allowNegative: false).minor ?? 0),
              ),
            ),
            if (onRemove != null)
              IconButton(
                key: ValueKey('bank-review-remove-${part.invoiceId}'),
                tooltip: l10n.bankReviewRemove(part.number),
                icon: const Icon(Icons.close),
                onPressed: enabled ? onRemove : null,
              ),
          ],
        ),
        const FormGap.small(),
      ],
    );
  }
}

/// The text an amount field of a plan starts with, as the business writes amounts of [currency].
String bankPlanAmountText(BuildContext context, int cents, String currency) =>
    amountInputText(cents, currency: currency, locale: appFormatOf(context).locale);

/// What becomes of the money no invoice takes: credit of the customer, seen and ticked. Where [mayResolve], one invoice
/// is paid whole and the person may also give the rest back or force the match.
class BankRestChoice extends StatelessWidget {
  const BankRestChoice({
    required this.restText,
    required this.rest,
    required this.mayResolve,
    required this.enabled,
    required this.note,
    required this.noteError,
    required this.onChanged,
    super.key,
  });

  /// The rest, formatted.
  final String restText;

  /// What was chosen; null when the person does not want the rest to stay as credit and chose nothing else yet.
  final BankRest? rest;
  final bool mayResolve, enabled;
  final TextEditingController note;
  final String? noteError;
  final ValueChanged<BankRest?> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final credit = Text(l10n.bankReviewRestCredit(restText));
    if (!mayResolve) {
      return CheckboxListTile(
        key: const ValueKey('bank-review-keep-credit'),
        contentPadding: EdgeInsets.zero,
        value: rest != null,
        onChanged: enabled ? (keeps) => onChanged(keeps ?? false ? BankRest.credit : null) : null,
        title: credit,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.invoiceMatchOver(restText)),
        RadioGroup<BankRest>(
          key: const ValueKey('bank-match-over-group'),
          groupValue: rest,
          onChanged: (chosen) => enabled ? onChanged(chosen) : null,
          child: Column(
            children: [
              RadioRow<BankRest>(key: const ValueKey('bank-match-keep-credit'), value: BankRest.credit, title: credit),
              RadioRow<BankRest>(key: const ValueKey('bank-match-credit-note'), value: BankRest.creditNote, title: Text(l10n.invoiceMatchCreditNote)),
              RadioRow<BankRest>(key: const ValueKey('bank-match-force'), value: BankRest.forced, title: Text(l10n.invoiceMatchForce)),
            ],
          ),
        ),
        if (rest == BankRest.forced)
          AppTextField(key: const ValueKey('bank-match-note'), controller: note, label: l10n.invoiceMatchNoteLabel, error: noteError, maxLines: 2),
      ],
    );
  }
}
