// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an invoice and its credit notes tell of each other, under the story of
// either page: the other document, which opens it, the reason, and what was or
// is to be paid back. Only what is recorded is told: no reason, no line.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../events/providers/event_providers.dart';
import '../../domain/invoice_balance.dart';
import '../../providers/money_providers.dart';
import '../../providers/pay_back_providers.dart';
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
class InvoiceCreditStory extends ConsumerWidget {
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
  Widget build(BuildContext context, WidgetRef ref) {
    final isCredit = invoice.totalCents < 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final other in _documentsOf(invoice, all)) ...[
          _link(context, other),
          if (!isCredit) ..._facts(context, ref, other),
        ],
        // A credit note tells its own reason and refund, with or without an
        // invoice that can still be read.
        if (isCredit) ..._facts(context, ref, invoice),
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
  List<Widget> _facts(BuildContext context, WidgetRef ref, Invoice note) {
    final reason = note.correctionReason.trim();
    return [
      if (reason.isNotEmpty) Text(context.l10n.tillDaySessionReason(creditNoteReasonText(context.l10n, reason))),
      ..._refund(context, ref, note),
    ];
  }

  /// Every part of [note] that was given back or waits, what is still to be paid
  /// back, and that the parts are being read or could not be; nothing on a
  /// credit note that is taken off its invoice.
  List<Widget> _refund(BuildContext context, WidgetRef ref, Invoice note) {
    final l = context.l10n;
    final money = appFormatOf(context).moneyIn(note.currency);
    final match = matches[note.id];
    final refunded = match != null && match.settles == MatchResolution.refunded;
    final due = creditNoteRefundDueCents(note, all: all, matches: matches);
    if (!refunded && due == 0) return const [];
    final read = ref.watch(payBackReadProvider);
    final recorded = read.parts[note.id] ?? const [];
    final asked = read.asked[note.id];
    final lines = [
      for (final part in recorded) _part(context, part, dayOf(part.paidAt)),
      // Recorded as one sum, without its parts.
      if (refunded && recorded.isEmpty)
        _part(
          context,
          CreditNoteRefund(
            invoiceId: note.id,
            amountCents: match.paidCents.abs(),
            paidAt: match.matchedAt,
            pending: match.pending,
          ),
          dayOf(match.matchedAt),
        ),
      if (asked != null) _part(context, asked, asked.paidAt),
    ];
    final waiting = [...recorded, ?asked].where((p) => p.pending).fold(0, (sum, p) => sum + p.amountCents);
    return [
      for (final (i, line) in lines.indexed)
        Text(line, key: ValueKey('invoice-story-refund-${note.id}-$i')),
      if (due > 0 && waiting < due)
        Text(l.creditStoryToPayBack(money.formatMinor(due)), key: ValueKey('invoice-story-due-${note.id}')),
      ...switch (read.waitOf(note.id)) {
        _ when read.isFailed => [
          Text(l.payBackUnread, key: ValueKey('invoice-story-refunds-unread-${note.id}')),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              key: ValueKey('invoice-story-refunds-retry-${note.id}'),
              onPressed: () => ref
                ..invalidate(creditNoteRefundsProvider)
                ..invalidate(eventsProvider),
              child: Text(l.commonRetry),
            ),
          ),
        ],
        PayBackWait.reading => [
          Text(l.payBackReading, key: ValueKey('invoice-story-refunds-reading-${note.id}')),
        ],
        _ => const <Widget>[],
      },
    ];
  }

  /// One [part] in words: its amount, its [day] and its way. One recorded
  /// without a way tells its amount and its day.
  String _part(BuildContext context, CreditNoteRefund part, DateTime day) {
    final l = context.l10n;
    final format = appFormatOf(context);
    // The documents of one story share their currency.
    final amount = format.moneyIn(invoice.currency).formatMinor(part.amountCents);
    final way = part.way;
    return [
      switch ((part.keptAsCredit, part.pending)) {
        (true, true) => l.creditStoryKeepWaits(amount),
        (true, false) => l.creditStoryKept(amount),
        (false, true) => l.creditStoryPayBackWaits(amount),
        (false, false) => l.creditStoryPaidBack(amount),
      },
      format.dates(DateShape.monthDay).format(day),
      if (way != null && !part.keptAsCredit) ?refundWayName(l, way),
    ].join(' · ');
  }
}
