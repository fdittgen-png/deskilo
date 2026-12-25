// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads while they choose an invoice for a movement in: the
// movement in the bank's own words, and the open invoices with why each fits.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/capitalize.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_split_plan.dart';
import '../../domain/bank/bank_split_proposal.dart';
import '../../providers/recorded_bank_lines.dart' show BankMovementWords;
import 'bank_split_review_parts.dart' show bankPlanAmountText;

/// The movement [line] as the bank told it: amount and day, the payer, the reference and the bank's own text.
class BankMovementFacts extends StatelessWidget {
  const BankMovementFacts({required this.line, super.key});

  final StoredBankLine line;

  @override
  Widget build(BuildContext context) {
    final format = appFormatOf(context);
    final amount = format.moneyIn(line.currency).formatMinor(line.amountCents);
    return Column(
      key: const ValueKey('bank-movement-facts'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$amount · ${format.dates(DateShape.date).format(line.bookingDate)}', style: Theme.of(context).textTheme.titleMedium),
        for (final words in BankMovementWords.all(line)) Text(words),
      ],
    );
  }
}

/// Why [invoice] fits [line], in words: 'Amount equal, number in the text, 2 days apart'.
String _marksText(AppLocalizations l10n, StoredBankLine line, OpenInvoice invoice) {
  final marks = BankCandidateMarks.of(line, invoice, freeCents: BankSplitPlan.of(line).freeCents);
  final said = [
    for (final mark in BankCandidateMark.values)
      if (marks.has(mark))
        switch (mark) {
          BankCandidateMark.amountEqual => l10n.bankMarkAmount,
          BankCandidateMark.numberInText => l10n.bankMarkNumber,
          BankCandidateMark.referenceEqual => l10n.bankMarkReference,
          BankCandidateMark.samePayer => l10n.bankMarkPayer,
        },
    l10n.bankMarkDays(marks.daysApart),
  ].join(', ');
  return capitalizeFirst(said, locale: l10n.localeName);
}

/// The open invoices [item] can pay, the likely ones first: the suggestions, then the other candidates, then the rest.
List<OpenInvoice> bankInvoicesFor(BankWorkItem item, List<OpenInvoice> open) => {
  for (final i in [
    for (final s in item.suggestions) s.invoice,
    ...BankSplitProposal.of(item.line, open).candidates,
    ...open,
  ])
    if (i.currency == item.line.currency) i.id: i,
}.values.toList();

/// One open invoice to choose for [line]: its number and what it owes, its customer, and why it fits.
class BankInvoiceTile extends StatelessWidget {
  const BankInvoiceTile({required this.rowKey, required this.line, required this.invoice, required this.onTap, super.key});

  /// The key of the row a person taps: a recording names the tap by it.
  final Key rowKey;

  final StoredBankLine line;
  final OpenInvoice invoice;

  /// Chooses the invoice; null while a decision is sent.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    key: rowKey,
    title: Text(invoice.number),
    subtitle: Text('${invoice.memberName}\n${_marksText(context.l10n, line, invoice)}'),
    isThreeLine: true,
    trailing: Text(appFormatOf(context).moneyIn(invoice.currency).formatMinor(invoice.dueCents)),
    onTap: onTap,
  );
}

/// The invoices that can join [plan], with a search, under the name of each customer.
class BankInvoiceSearch extends StatefulWidget {
  const BankInvoiceSearch({required this.line, required this.plan, required this.open, required this.onChosen, super.key});

  final StoredBankLine line;
  final BankSplitPlan plan;

  /// The open invoices in the order they are listed while nothing is chosen.
  final List<OpenInvoice> open;
  final ValueChanged<OpenInvoice> onChosen;

  @override
  State<BankInvoiceSearch> createState() => _BankInvoiceSearchState();
}

class _BankInvoiceSearchState extends State<BankInvoiceSearch> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final money = appFormatOf(context).moneyIn(widget.line.currency);
    final groups = addableInvoices(
      widget.plan,
      widget.open,
      query: _query.text,
      amountsOf: (i) => [bankPlanAmountText(context, i.dueCents, i.currency), money.formatMinor(i.dueCents)],
    );
    final found = {for (final g in groups) for (final i in g.invoices) i.id};
    Widget tile(OpenInvoice i) => BankInvoiceTile(
      rowKey: ValueKey('bank-match-invoice-${i.id}'),
      line: widget.line,
      invoice: i,
      onTap: () => widget.onChosen(i),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          key: const ValueKey('bank-invoice-search'),
          controller: _query,
          label: context.l10n.bankReviewSearch,
          onChanged: (_) => setState(() {}),
        ),
        const FormGap.small(),
        if (found.isEmpty) Text(context.l10n.bankMatchNoInvoice, key: const ValueKey('bank-match-none')),
        // The first choice keeps the likely ones on top; a further one is looked for by customer.
        if (widget.plan.parts.isEmpty && _query.text.trim().isEmpty)
          for (final i in widget.open) if (found.contains(i.id)) tile(i) else const SizedBox.shrink()
        else
          for (final g in groups) ...[
            Text(g.customerName, key: ValueKey('bank-customer-group-${g.customerId}'), style: Theme.of(context).textTheme.titleSmall),
            for (final i in g.invoices) tile(i),
          ],
      ],
    );
  }
}
