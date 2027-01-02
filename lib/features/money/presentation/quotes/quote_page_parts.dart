// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4492 -- the parts of a quote's page, on the invoice page's anatomy: who
// and how much with the state said once (the summary), what is offered (the
// lines), the revisions, and the document the customer holds. A sent
// revision is shown as it was frozen; a draft shows no amount, they are
// worked out when it is sent.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show CommercialSupply;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/ui/kit/kit_card.dart';
import '../../domain/customer_quote.dart';
import '../../domain/order_next_step.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../engagements/follow_line_button.dart';
import '../quote_print.dart';
import '../standalone/line_facts.dart';
import '../standalone/line_pricing.dart' show savedLinePriceFacts;
import '../widgets/document_handover_lines.dart';
import '../widgets/goods_abroad_notice.dart';
import 'document_vat_lines.dart';
import 'quote_decision_sheet.dart';
import 'quote_text.dart';

/// Who the offer is for, how much it comes to once sent, and where it
/// stands: the state is said here and nowhere else on the page.
class QuoteSummaryCard extends ConsumerWidget {
  const QuoteSummaryCard({super.key, required this.workspaceId, required this.quote, this.customer, this.next});

  /// The business whose document it is.
  final String workspaceId;

  /// The step that comes next, said to a person who may not take it; null for one who finds its button.
  final SalesStep? next;

  final CustomerQuote quote;

  /// The customer's name, once the customers are read.
  final String? customer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final quiet = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final shown = quote.shown;
    return KitCard(
      key: const ValueKey('quote-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: AppSpacing.sm,
        children: [
          if (customer case final name?)
            Text(
              name,
              key: const ValueKey('quote-customer'),
              style: theme.textTheme.titleSmall,
            ),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (quote.amendment != null && shown!.missing.isNotEmpty)
                Text(l10n.draftTotalOpen, key: const ValueKey('quote-total-open')),
              if (quote.saidTotals case final totals?)
                Text(
                  quote.amendment == null
                      ? quoteAmount(context, totals)
                      : revisionTotalText(context, quote.current!.revision, totals),
                  key: const ValueKey('quote-total'),
                  style: theme.textTheme.headlineMedium?.emphasised.copyWith(
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                )
              else if (shown?.missing.isNotEmpty ?? false)
                Text(l10n.draftTotalOpen, key: const ValueKey('quote-total-open')),
              quoteStatusChip(l10n, quote, key: const ValueKey('quote-status')),
            ],
          ),
          if (quote.saidTotals case final totals?) DocumentVatLines(totals: totals),
          if (quote.amendment case final next?) ...[
            Text(
              l10n.salesAmendedQuote('${next.revision}', '${quote.current!.revision}'),
              key: const ValueKey('quote-amendment'),
            ),
            if (next.missing.isEmpty)
              Text(
                draftNetText(context, next.lines, chargesVat: ref.watch(businessChargesVatProvider)),
                key: const ValueKey('quote-amendment-net'),
                style: quiet,
              ),
          ],
          if (next case final step?)
            Text(
              l10n.salesNextStepByOthers(quoteStepLabel(l10n, quote, step)),
              key: const ValueKey('quote-next-by-others'),
              style: quiet,
            ),
          if (shown != null) ...[
            Text(
              l10n.quoteValidUntil(quoteDate(context, shown.validUntil)),
              style: quiet,
            ),
            if (shown.header.requestedOn case final day?)
              Text(l10n.orderWantedBy(quoteDate(context, day)), key: const ValueKey('quote-wanted-by'), style: quiet),
            if (shown.buyerReference.isNotEmpty)
              Text(l10n.quoteReferenceLine(shown.buyerReference), style: quiet),
            if (shown.purchaseOrder.isNotEmpty)
              Text(l10n.quoteOrderLine(shown.purchaseOrder), style: quiet),
            // how the goods change hands and where they go, as the revision shown says it
            DocumentHandoverLines(
              subjectId: quote.subjectId,
              handover: shown.header.handover,
              lines: shown.lines,
              style: quiet,
            ),
            GoodsAbroadNotice(
              document: (workspaceId: workspaceId, subjectId: quote.subjectId, isOrder: false, id: quote.id),
              answer: shown.goodsAbroad,
            ),
          ],
          // What the issuer recorded, never a customer's signature; a linked customer's own answer is nobody's record.
          if (quote.decision case final decision?)
            Text(
              // #5002 -- the generated order is (date, source): named here so it cannot swap again
              decision.recordedByIssuer
                  ? l10n.quoteDecisionByIssuer(
                      quoteDate(context, decision.decidedOn),
                      quoteSourceLabel(l10n, decision.source),
                    )
                  : l10n.quoteDecisionByLinkedBusiness(quoteDate(context, decision.decidedOn)),
              key: const ValueKey('quote-decision'),
              style: quiet,
            ),
          if (quote.decision?.evidence case final note? when note.isNotEmpty)
            Text(l10n.quoteDecisionNote(note), key: const ValueKey('quote-decision-note'), style: quiet),
          if (quote.setAside case final aside?)
            Text(
              l10n.quoteSetAsideOn(appFormatOf(context).date(aside.at), aside.reason),
              key: const ValueKey('quote-set-aside-on'),
            ),
          // while an amendment is written the page is about the draft, which does change
          if (quote.current != null && quote.reference != null && quote.amendment == null)
            Text(
              l10n.quoteSentAs(quote.reference!),
              key: const ValueKey('quote-sent-as'),
              style: quiet,
            ),
        ],
      ),
    );
  }
}

/// What is offered, line by line, and the notes for the customer.
class QuoteLinesCard extends StatelessWidget {
  const QuoteLinesCard({
    super.key,
    required this.quote,
    required this.shown,
    required this.workspaceId,
    required this.canFollow,
  });

  final CustomerQuote quote;
  final QuoteRevision shown;
  final String workspaceId;

  /// Whether an accepted line offers its engagement.
  final bool canFollow;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final quiet = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return KitCard(
      key: const ValueKey('quote-lines'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          KitLabel(l10n.standaloneInvoiceLines),
          for (final (i, line) in shown.lines.indexed)
            Row(
              key: ValueKey('quote-line-$i'),
              spacing: AppSpacing.md,
              children: [
                Expanded(
                  flex: 2,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(numberedLineText(line)),
                      Text(
                        quoteLineText(l10n, appFormatOf(context), line, shown.totals?.currency ?? appFormatOf(context).currencyCode),
                        style: quiet,
                      ),
                      // where the price comes from, kept beside a sent revision's frozen line
                      LineFactsArea(
                        facts: savedLinePriceFacts(
                          l10n,
                          appFormatOf(context),
                          line,
                          currency: shown.totals?.currency ?? appFormatOf(context).currencyCode,
                          key: 'quote-line-$i-price-source',
                        ),
                      ),
                    ],
                  ),
                ),
                // An accepted line is followed as an engagement of its own.
                if (canFollow && line.lineId != null && CommercialSupply.fromWire(line.supply) != CommercialSupply.goods)
                  // its words wrap where the text is large, they never push the line out of the card
                  Flexible(
                    child: FollowLineButton(
                      workspaceId: workspaceId,
                      quoteId: quote.id,
                      lineId: line.lineId!,
                    ),
                  ),
              ],
            ),
          if (shown.totals == null)
            Text(
              l10n.quoteAmountsOnSend,
              key: const ValueKey('quote-amounts-on-send'),
              style: quiet,
            ),
          if (shown.notes.isNotEmpty) ...[
            KitLabel(l10n.quoteFieldNotes),
            Text(shown.notes),
          ],
        ],
      ),
    );
  }
}

/// The revisions of a quote that has more than one: a sent one never
/// changes, an amendment is another revision.
class QuoteRevisionsCard extends StatelessWidget {
  const QuoteRevisionsCard({super.key, required this.quote});

  final CustomerQuote quote;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return KitCard(
      key: const ValueKey('quote-revisions'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.sm,
        children: [
          KitLabel(l10n.quoteRevisionsTitle),
          for (final r in quote.revisions)
            Text(
              l10n.quoteRevisionLine(
                '${r.revision}',
                r.sent ? l10n.quoteStatusSent : l10n.invoicingStatusDraft,
              ),
              key: ValueKey('quote-revision-${r.revision}'),
            ),
        ],
      ),
    );
  }
}

/// The offer as a document: what the customer holds, to look at, save or
/// share. Drawn only for a quote something was sent of.
class QuoteDocumentCard extends ConsumerWidget {
  const QuoteDocumentCard({
    super.key,
    required this.quote,
    required this.workspaceId,
  });

  final CustomerQuote quote;
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return KitCard(
      key: const ValueKey('quote-document'),
      child: Row(
        spacing: AppSpacing.md,
        children: [
          Icon(Icons.description_outlined, color: theme.colorScheme.primary),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.reportDocQuote, style: theme.textTheme.titleSmall),
                Text(
                  l10n.invoicePagePdfHint,
                  style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          TextButton(
            key: const ValueKey('quote-print'),
            onPressed: () => QuotePrint(
              context,
              ref,
            ).show(workspaceId: workspaceId, quote: quote),
            child: Text(l10n.invoicePageView),
          ),
        ],
      ),
    );
  }
}
