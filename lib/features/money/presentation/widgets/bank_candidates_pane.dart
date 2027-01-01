// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the movement chosen at the desk may settle: a supplier's credit, a
// payment a customer announced, the invoices its text names, the open ones.

import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_split_proposal.dart';
import 'bank_invoice_list.dart';
import 'bank_recorded_payments_page.dart' show bankProposedPayments;
import 'bank_split_review.dart' show bankDeclaredChoice;
import 'bank_spread_parts.dart' show bankSetNames;
import 'bank_supplier_refund_dialog.dart';
import 'bank_till_deposit_dialog.dart';

/// The right half of the desk for [item]; every row is a proposal that the
/// review asks to confirm.
class BankCandidatesPane extends StatelessWidget {
  const BankCandidatesPane({required this.item, required this.open, required this.onDecide, super.key});

  final BankWorkItem item;

  /// The open invoices of the business.
  final List<OpenInvoice> open;

  /// Opens the review with what was pressed, or with [ends] the ends that are no invoice; null while a decision is sent.
  final void Function({String? proposed, SupplierRefund? credit, TillDeposit? deposit, bool ends, bool cards, bool recorded})? onDecide;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(item.line.currency).formatMinor;
    final proposal = BankSplitProposal.of(item.line, open).plan;
    final set = proposal.parts;
    final decide = onDecide;
    return ListView(
      key: const ValueKey('bank-candidates'),
      children: [
        BankMovementFacts(line: item.line),
        // What a supplier owes, before any invoice: one click matches the movement.
        for (final c in item.line.supplierMoney.credits)
          BankSupplierRefundTile(
            tileKey: ValueKey('bank-refund-credit-${c.creditId}'),
            refund: c,
            currency: item.line.currency,
            onTap: decide == null ? null : () => decide(credit: c),
          ),
        // The cash of the till that stands out; every other one waits among the ends.
        if (item.line.tillMoney.suggested case final deposit?)
          BankTillDepositTile(
            deposit: deposit,
            currency: item.line.currency,
            onChosen: decide == null ? null : () => decide(deposit: deposit),
          ),
        // The days of card sales that make exactly the movement; any other choice waits among the ends.
        if (item.line.tillMoney.cards.exactly(item.line.leftBesideTillCents) case final days when days.isNotEmpty)
          ListTile(
            key: const ValueKey('bank-cards-suggested'),
            leading: const Icon(Icons.credit_card),
            title: Text(l10n.bankTillCardsTitle),
            subtitle: Text(l10n.bankTillCardsFits),
            trailing: Text(money(item.line.leftBesideTillCents)),
            onTap: decide == null ? null : () => decide(cards: true),
          ),
        // The payments recorded by hand that a payment service pays out with it; any other choice waits among the ends.
        if (bankProposedPayments(item) case final payments when payments.isNotEmpty)
          ListTile(
            key: const ValueKey('bank-recorded-suggested'),
            leading: const Icon(Icons.payments_outlined),
            title: Text(l10n.bankServicePayoutTitle),
            subtitle: Text(l10n.bankServicePayoutLine(payments.length)),
            trailing: Text(money(item.line.amountCents)),
            onTap: decide == null ? null : () => decide(recorded: true),
          ),
        // Money in that pays no invoice: a customer's payment, a payout, set aside.
        if (item.line.status == BankLineStatus.open)
          ListTile(
            key: const ValueKey('bank-other-end'),
            leading: const Icon(Icons.more_horiz),
            title: Text(l10n.bankChooseOtherEnd),
            onTap: decide == null ? null : () => decide(ends: true),
          ),
        // The payments customers declared of its amount, before any invoice.
        for (final p in item.line.declaredCandidates)
          ListTile(
            key: ValueKey('bank-candidate-declared-${p.id}'),
            leading: const Icon(Icons.how_to_reg_outlined),
            title: Text(p.payer),
            subtitle: Text(l10n.bankMatchDeclaredHeading),
            trailing: Text(money(p.amountCents)),
            onTap: decide == null ? null : () => decide(proposed: bankDeclaredChoice(p.id)),
          ),
        if (set.length > 1)
          ListTile(
            key: const ValueKey('bank-candidate-set'),
            leading: const Icon(Icons.auto_awesome_outlined),
            title: Text(l10n.bankReviewSet(set.length, money(proposal.appliedCents))),
            subtitle: Text(bankSetNames(proposal)),
            onTap: decide,
          ),
        for (final i in bankInvoicesFor(item, open))
          BankInvoiceTile(
            rowKey: ValueKey('bank-candidate-${i.id}'),
            line: item.line,
            invoice: i,
            onTap: decide == null ? null : () => decide(proposed: i.id),
          ),
      ],
    );
  }
}
