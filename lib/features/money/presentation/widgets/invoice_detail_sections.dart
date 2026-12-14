// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/billing_rules.dart';
import '../../domain/einvoice_gateway.dart';
import '../../domain/invoice_line_text.dart';
import '../invoice_journey.dart';
import '../invoice_status.dart';
import '../report_strings_l10n.dart';
import 'bill_view_cards.dart';
import 'einvoice_receipt_line.dart';
import 'invoice_line_measure.dart';
import 'sent_einvoice_download.dart';

/// The parts of the invoice sheet below the header: what the document
/// says, the settlement trail, the timeline and the actions.
class InvoiceDetailSections {
  const InvoiceDetailSections({
    required this.invoice,
    required this.canIssue,
    required this.isEu,
    required this.reminder,
    required this.replacedByNumber,
    required this.transmission,
    required this.journey,
    this.balance,
  });

  final Invoice invoice;
  final bool canIssue;
  final bool isEu;
  final ({int count, DateTime last})? reminder;
  final String replacedByNumber;
  final InvoiceTransmission? transmission;
  final InvoiceJourney? journey;

  /// #4854 — what the invoice still owes; null shows the total alone.
  final InvoiceBalance? balance;

  Widget kindRow(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      key: const ValueKey('invoice-detail-kind'),
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        children: [
          Icon(
            switch (invoice.kind) {
              InvoiceKind.subscription => Icons.event_repeat_outlined,
              InvoiceKind.usage => Icons.receipt_long_outlined,
              InvoiceKind.settlement => Icons.merge_outlined,
              InvoiceKind.full => Icons.description_outlined,
              InvoiceKind.unknown => Icons.help_outline,
            },
            size: 16,
            color: theme.colorScheme.primary,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              invoiceKindLabel(l10n, invoice.kind),
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The positions as the PDF prints them, the tax inside them, the balance.
  List<Widget> amounts(BuildContext context, {required bool association}) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final currency = appFormatOf(context).moneyIn(invoice.currency);
    return [
      // The positions, exactly as the PDF prints them.
      for (final (i, position) in invoice.lines.indexed)
        Padding(
          key: ValueKey('invoice-detail-line-$i'),
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      invoiceLineText(
                        reportStringsOf(l10n, formatLocale: appFormatOf(context).locale),
                        position,
                        association: association,
                        period: invoice.period,
                      ),
                    ),
                    // #4162 -- an issued commercial line's exact measure.
                    if (invoiceLineMeasureText(l10n, position, appFormatOf(context)) case final measure?)
                      Text(
                        measure,
                        key: ValueKey('invoice-detail-line-measure-$i'),
                        style: theme.textTheme.bodySmall,
                      ),
                    // #4436 -- the lots and pieces a goods line took, frozen with the invoice.
                    if (invoiceLineTracksText(l10n, invoice.lineTracks[position.commercialLineId] ?? const []) case final tracks?)
                      Text(
                        tracks,
                        key: ValueKey('invoice-detail-line-tracks-$i'),
                        style: theme.textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Text(currency.formatMinor(position.amountCents)),
            ],
          ),
        ),
      const Divider(),
      // What of the charges is tax (0072). Shown as an explanation
      // of the amount, never as an addition to it: the prices the
      // member agreed to already include it. #4859 a credit note's tax is
      // negative, and stated as its invoice's is.
      for (final total in invoice.vatTotals)
        if (total.vatCents != 0)
          Padding(
            key: ValueKey('invoice-detail-vat-${total.percent}'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.vatPdfVatRate(appFormatOf(context).ratePercent(total.percent)),
                    style: TextStyle(color: theme.hintColor),
                  ),
                ),
                Text(
                  currency.formatMinor(total.vatCents),
                  style: TextStyle(color: theme.hintColor),
                ),
              ],
            ),
          ),
      Row(
        children: [
          Expanded(
            child: Text(
              l10n.billInvoiceTotal,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Text(
            currency.formatMinor(invoice.totalCents),
            key: const ValueKey('invoice-detail-total'),
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
      if (balance case final balance?)
        ...invoiceBalanceLines(l10n, balance, currency.formatMinor),
    ];
  }

  /// #804 — what a settlement regroups, position by position.
  List<Widget> settlementTrail(
    BuildContext context, {
    required bool association,
  }) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    final currency = appFormatOf(context).moneyIn(invoice.currency);
    Widget line(String text) => _detailLine(theme, text);
    return [
      const Divider(height: AppSpacing.xl),
      Text(l10n.settlementRegroups, style: theme.textTheme.titleSmall),
      for (final source in invoice.settles)
        Padding(
          key: ValueKey('settlement-source-${source.invoiceId}'),
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        source.number,
                        if (source.period != null) source.period!,
                        invoiceKindLabel(l10n, source.kind),
                      ].join(' · '),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  Text(currency.formatMinor(source.totalCents)),
                ],
              ),
              // The positions of the ORIGINAL, so the trail
              // does not stop at a number.
              for (final position in source.lines)
                Padding(
                  padding: const EdgeInsets.only(left: AppSpacing.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          invoiceLineText(
                            reportStringsOf(l10n, formatLocale: appFormatOf(context).locale),
                            position,
                            association: association,
                            period: source.period,
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: muted,
                          ),
                        ),
                      ),
                      Text(
                        currency.formatMinor(position.amountCents),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: muted,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      line(l10n.settlementVatNote),
    ];
  }

  /// Lifecycle facts: the correction chain, the payment that closed it,
  /// the reminders sent, the annex it carries.
  List<Widget> timeline(BuildContext context, InvoiceMatch? standingMatch) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final currency = appFormatOf(context).moneyIn(invoice.currency);
    final dateFormat = appFormatOf(context).dates(DateShape.date);
    Widget line(String text) => _detailLine(theme, text);
    final sent = transmission;
    // The platform's answer, in the reader's language.
    final sentStatus = _sentStatusWord(l10n, sent?.status);

    return [
      // Lifecycle facts: the correction chain, the payment that
      // closed it, the reminders sent, the annex it carries.
      if (journey != null &&
          (invoice.replacesNumber.isNotEmpty ||
              replacedByNumber.isNotEmpty ||
              standingMatch != null ||
              reminder != null ||
              sent != null))
        Padding(
          key: const ValueKey('invoice-detail-timeline'),
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Text(
            l10n.journeyTimelineTitle,
            style: theme.textTheme.titleSmall,
          ),
        ),
      if (invoice.replacesNumber.isNotEmpty)
        line(
          l10n.invoicePdfReplacesNumber(invoice.replacesNumber),
        ),
      if (replacedByNumber.isNotEmpty)
        line(l10n.invoiceReplacedBy(replacedByNumber)),
      if (standingMatch != null)
        line(
          l10n.invoiceMatchSummary(
            currency.formatMinor(standingMatch.paidCents),
            dateFormat.format(standingMatch.matchedAt),
          ),
        ),
      if (standingMatch != null && standingMatch.note.isNotEmpty)
        line(standingMatch.note),
      if (reminder != null)
        line(
          factLine(l10n, [
            l10n.invoiceRemindedBadge(reminder!.count),
            l10n.invoiceRemindedLast(dateFormat.format(reminder!.last)),
          ]),
        ),
      // Did it LEAVE, and what came back (0073). A rehearsal
      // names its environment so it never reads as the real
      // submission (#393).
      if (sent != null)
        line(
          factLine(l10n, [
            l10n.invoiceSentOn(dateFormat.format(sent.sentAt), sentStatus),
            if (sent.isTestSend)
              l10n.valueInParens(
                sent.environment.toUpperCase(),
                l10n.invoiceSentTestChip,
              ),
          ]),
        ),
      if (sent != null && sent.externalId.isNotEmpty) line(sent.externalId),
      // #2358 — what the national channel said afterwards.
      if (sent != null)
        EInvoiceReceiptLine(
          key: const ValueKey('invoice-detail-einvoice-receipt'),
          transmission: sent,
          workspaceId: invoice.workspaceId,
          canAsk: canIssue,
        ),
      // #4120 — what left, exactly as stored, for those who may issue.
      if (sent != null && canIssue) SentEInvoiceDownload(invoiceId: invoice.id),
      if (invoice.detailed)
        line(
          l10n.invoiceAnnexSummary(
            invoice.detailLedger.length,
            invoice.attendance.length,
          ),
        ),
      line(
        l10n.invoicePdfSignatureValue(
        '${invoice.signature.substring(0, invoice.signature.length < 12 ? invoice.signature.length : 12)}…',
      ),
      ),
    ];
  }
}

Widget _detailLine(ThemeData theme, String text) => Padding(
  padding: const EdgeInsets.only(top: AppSpacing.xs),
  child: Text(
    text,
    style: theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    ),
  ),
);

/// The platform's answer, in the reader's language (#3335: also the two
/// unsettled phases).
String _sentStatusWord(
  AppLocalizations l10n,
  EInvoiceSubmissionStatus? status,
) => switch (status) {
  EInvoiceSubmissionStatus.accepted => l10n.invoiceSendStatusAccepted,
  EInvoiceSubmissionStatus.rejected => l10n.invoiceSendStatusRejected,
  EInvoiceSubmissionStatus.failed => l10n.invoiceSendStatusFailed,
  EInvoiceSubmissionStatus.inProgress => l10n.invoiceSendStatusInProgress,
  EInvoiceSubmissionStatus.uncertain => l10n.invoiceSendStatusUncertain,
  null => '',
};
