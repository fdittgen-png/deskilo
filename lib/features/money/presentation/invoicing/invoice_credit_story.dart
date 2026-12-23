// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invoice and its credit notes tell of each other, under the story of
// either page: the other document, which opens it, the reason, and what was or
// is to be paid back. Only what is recorded is told: no reason, no line.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/invoice_balance.dart';
import 'credit_note_words.dart';

/// The documents [InvoiceCreditStory] tells of, seen from one of them: the
/// invoice a credit note credits, or the live credit notes of an invoice,
/// the first issued first.
List<Invoice> _documentsOf(Invoice invoice, Iterable<Invoice> all) =>
    invoice.totalCents < 0
    ? [
        for (final i in all)
          if (i.id == invoice.creditOfInvoiceId) i,
      ]
    : (liveCreditNotesOf(invoice, all).toList()
        ..sort((a, b) => a.issuedAt.compareTo(b.issuedAt)));

/// The credit notes of an invoice, or the invoice of a credit note, each with
/// its day, and of the credit note its reason and its refund.
class InvoiceCreditStory extends StatelessWidget {
  const InvoiceCreditStory({
    super.key,
    required this.invoice,
    required this.all,
    required this.matches,
    required this.dayOf,
    required this.onOpen,
  });

  /// The document of the page.
  final Invoice invoice;

  /// Every document read, and what stands against each.
  final Iterable<Invoice> all;
  final Map<String, InvoiceMatch> matches;

  /// The business's calendar day of an instant.
  final DateTime Function(DateTime instant) dayOf;

  /// Opens the page of the other document.
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final isCredit = invoice.totalCents < 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final other in _documentsOf(invoice, all)) ...[
          _link(context, other),
          if (!isCredit) ..._facts(context, other),
        ],
        // A credit note tells its own reason and refund, with or without an
        // invoice that can still be read.
        if (isCredit) ..._facts(context, invoice),
      ],
    );
  }

  /// The line that names [other] with its day and opens it.
  Widget _link(BuildContext context, Invoice other) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final theme = Theme.of(context);
    final credit = other.totalCents < 0;
    return InkWell(
      key: ValueKey('invoice-story-${credit ? 'credit' : 'invoice'}-${other.id}'),
      onTap: () => onOpen(other.id),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          spacing: AppSpacing.sm,
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    credit
                        ? l.creditStoryCredited(
                            other.number,
                            format.moneyIn(other.currency).formatMinor(other.totalCents),
                          )
                        : l.creditStoryInvoice(other.number),
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
                  Text(
                    format.dates(DateShape.monthDay).format(dayOf(other.issuedAt)),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: theme.colorScheme.primary),
          ],
        ),
      ),
    );
  }

  /// The reason of credit note [note], where one was recorded, and its refund.
  List<Widget> _facts(BuildContext context, Invoice note) {
    final reason = note.correctionReason.trim();
    return [
      if (reason.isNotEmpty) Text(context.l10n.tillDaySessionReason(creditNoteReasonText(context.l10n, reason))),
      if (_refund(context, note) case final refund?) Text(refund),
    ];
  }

  /// What was paid back on [note] and when, what waits for its approval, or
  /// what is still to be paid back; null when nothing is.
  String? _refund(BuildContext context, Invoice note) {
    final l = context.l10n;
    final format = appFormatOf(context);
    final currency = format.moneyIn(note.currency);
    final match = matches[note.id];
    if (match != null && match.settles == MatchResolution.refunded) {
      final amount = currency.formatMinor(match.paidCents.abs());
      return match.pending
          ? l.creditStoryPayBackWaits(amount)
          : '${l.creditStoryPaidBack(amount)} · '
                '${format.dates(DateShape.monthDay).format(dayOf(match.matchedAt))}';
    }
    final due = creditNoteRefundDueCents(note, all: all, matches: matches);
    return due > 0 ? l.creditStoryToPayBack(currency.formatMinor(due)) : null;
  }
}
