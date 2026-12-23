// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a fee statement is owed: the bill the business made, or the supplier's invoice, a difference between the two amounts,
// and the bills of the supplier that belong to no statement yet.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../domain/session_fee_statements.dart';
import 'session_fee_words.dart';

/// The bill, the invoice and the differences of [statement]. [unlinked] counts the supplier's bills that belong to no
/// statement; [onLink] links one, [onOpenBill] opens a bill, and [onMakeAgain] makes the bill again after a rejection (null
/// where the invoice is awaited instead).
class SessionFeeOwedCard extends StatelessWidget {
  const SessionFeeOwedCard({
    super.key,
    required this.statement,
    required this.unlinked,
    required this.onLink,
    required this.onOpenBill,
    required this.onMakeAgain,
  });

  final SessionFeeStatement statement;
  final int unlinked;
  final VoidCallback? onLink;
  final ValueChanged<String> onOpenBill;
  final VoidCallback? onMakeAgain;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    String money(int minor) =>
        format.money(minor, currency: statement.currency);
    final standing = FeeStanding.of(statement);
    final document = statement.document;
    final invoice = statement.invoice;
    final open = statement.openDifferenceMinor;
    // the invoice takes no other bill's place once it is what is owed, unless it was rejected
    final links =
        document == null ||
        document.dead ||
        (statement.generated && invoice == null);
    String number(SessionFeeBill bill) =>
        bill.reference.isEmpty ? l10n.sessionFeeBillNoNumber : bill.reference;
    return Column(
      key: const ValueKey('fee-owed'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.sessionFeeBillTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const FormGap.small(),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: StatusChip(
            key: const ValueKey('fee-standing'),
            label: feeStandingWord(l10n, standing),
            tone: feeStandingTone(standing),
            whole: true,
          ),
        ),
        if (document != null) ...[
          const FormGap.small(),
          Text(
            statement.generated
                ? l10n.sessionFeeBillGenerated(money(document.grossMinor))
                : l10n.sessionFeeBillInvoice(
                    number(document),
                    money(document.grossMinor),
                  ),
            key: const ValueKey('fee-document'),
          ),
          if (statement.generated && invoice != null)
            Text(l10n.sessionFeeBillEvidence(number(invoice))),
        ],
        if (open != null && invoice != null) ...[
          const FormGap.small(),
          InlineBanner(
            key: const ValueKey('fee-difference-open'),
            icon: Icons.difference_outlined,
            text: l10n.sessionFeeDifferenceOpen(
              money(invoice.grossMinor),
              money(statement.totalMinor),
              money(open),
            ),
          ),
        ] else if (statement.acceptedDifferenceMinor case final accepted?) ...[
          const FormGap.small(),
          Text(
            l10n.sessionFeeDifferenceAccepted(money(accepted)),
            key: const ValueKey('fee-difference-accepted'),
          ),
        ],
        if (statement.billRejected && onMakeAgain == null) ...[
          const FormGap.small(),
          Text(l10n.sessionFeeBillRejectedAwaits),
        ],
        if (links && unlinked > 0) ...[
          const FormGap.small(),
          Text(
            l10n.sessionFeeUnlinked(unlinked),
            key: const ValueKey('fee-unlinked'),
          ),
        ],
        const FormGap.small(),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (document != null)
              OutlinedButton(
                key: const ValueKey('fee-open-bill'),
                onPressed: () => onOpenBill(document.purchaseId),
                child: Text(l10n.sessionFeeBillOpen),
              ),
            if (links)
              OutlinedButton(
                key: const ValueKey('fee-link'),
                onPressed: onLink,
                child: Text(l10n.sessionFeeLink),
              ),
            if (statement.billRejected && onMakeAgain != null)
              FilledButton(
                key: const ValueKey('fee-bill-again'),
                onPressed: onMakeAgain,
                child: Text(l10n.sessionFeeBillAgain),
              ),
          ],
        ),
      ],
    );
  }
}
