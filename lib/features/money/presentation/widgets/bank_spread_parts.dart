// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the page of a statement says of a movement that several customers share: who is on it, what is free on it, and
// the way out where it is the payment of one customer already.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_split_plan.dart';

/// The invoice [number] with the name of its [customer], where the server says one.
String bankPartName(String customer, String number) => customer.isEmpty ? number : '$customer · $number';

/// The invoices of a proposed set in one line: with the names where they are of [plan]'s several customers.
String bankSetNames(BankSplitPlan plan) => [
  for (final p in plan.parts)
    if (plan.hasSeveralCustomers) bankPartName(p.customerName, p.number) else p.number,
].join(', ');

/// Above the parts of a review: what [line] paid so far, by customer, and that the parts of [plan] are exactly what is
/// free. Nothing for a movement of one customer.
class BankSpreadHead extends StatelessWidget {
  const BankSpreadHead({required this.line, required this.plan, super.key});

  final StoredBankLine line;
  final BankSplitPlan plan;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = Theme.of(context).textTheme.titleSmall;
    String amount(int cents) => appFormatOf(context).moneyIn(line.currency).formatMinor(cents);
    final exact = plan.customerIds.length > 1 && plan.unallocatedCents == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (line.isSpread)
          Column(
            key: const ValueKey('bank-review-paid'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.bankSpreadPaid, style: title),
              for (final a in line.allocations) Text('${bankPartName(a.customer, a.number)} · ${amount(a.amountCents)}'),
              const FormGap.small(),
            ],
          ),
        if (exact)
          Padding(
            key: const ValueKey('bank-review-set'),
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: Text(l10n.bankReviewSet(plan.parts.length, amount(plan.appliedCents)), style: title),
          ),
      ],
    );
  }
}

/// Below the parts of a review: what stays free on the movement when several customers share it, or whose payment it is
/// already, with the way to take that back. Nothing for a movement of one customer.
class BankSpreadFoot extends StatelessWidget {
  const BankSpreadFoot({required this.line, required this.plan, required this.onTakeBack, super.key});

  final StoredBankLine line;
  final BankSplitPlan plan;

  /// Leaves the review for the undo of the recorded payment; null while a decision is sent.
  final VoidCallback? onTakeBack;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (plan.isOfAnother) {
      final owner = [line.paymentMemberName, ...line.allocations.map((a) => a.customer)].where((n) => n.isNotEmpty).firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            liveRegion: true,
            child: Text(
              owner == null ? l10n.refusalBankRecordedForOther : l10n.refusalBankRecordedFor(owner),
              key: const ValueKey('bank-review-of-another'),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
          OutlinedButton(key: const ValueKey('bank-review-take-back'), onPressed: onTakeBack, child: Text(l10n.bankRecordedTakeBack)),
        ],
      );
    }
    if (!plan.restStaysFree) return const SizedBox.shrink();
    final free = appFormatOf(context).moneyIn(line.currency).formatMinor(plan.unallocatedCents);
    return Text(l10n.bankSpreadRestFree(free), key: const ValueKey('bank-review-rest-free'));
  }
}
