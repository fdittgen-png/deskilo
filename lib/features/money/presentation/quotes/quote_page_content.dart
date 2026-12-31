// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a quote's page shows below its bar: the quote's own facts and lines, its deposit, its goods, its revisions and its
// document. The screen beside it holds the actions and what they answered.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/navigation/routes.dart';
import '../../../../core/state/keeps_shown_people.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/counterpart.dart';
import '../../domain/customer_quote.dart';
import '../../domain/delivery_destination.dart';
import '../../domain/goods_delivery.dart';
import '../../domain/order_next_step.dart';
import '../../domain/sales_contribution.dart' show SalesContributionSource;
import '../../providers/billing_customer_providers.dart';
import '../goods_delivery_section.dart';
import '../orders/counterpart_card.dart';
import '../orders/sales_contribution_section.dart';
import '../quote_print.dart';
import '../screens/money_view_data.dart';
import '../sent_invoice.dart';
import '../standalone/line_asks.dart';
import '../widgets/seller_facts_way.dart';
import 'quote_deposit_card.dart';
import 'quote_page_parts.dart';
import 'quote_text.dart';

/// The quote's sections, each a card: the summary, the lines, the revisions
/// and the document.
class QuotePageContent extends ConsumerWidget {
  const QuotePageContent({
    super.key,
    required this.quote,
    required this.workspaceId,
    required this.canIssue,
    required this.said,
    required this.missing,
    required this.asksForPart,
    required this.onFilled,
    this.scroll,
    this.deliveriesKey,
  });

  /// Moves the page, so that the screen can go to the deliveries, which [deliveriesKey] finds.
  final ScrollController? scroll;
  final Key? deliveriesKey;

  final CustomerQuote quote;
  final String workspaceId;
  final bool canIssue;

  /// What the last action answered when it was not done.
  final String? said;

  /// The facts [said] names, and what happens once the business's own are entered.
  final List<String> missing;
  final VoidCallback onFilled;

  /// Whether [said] names a part of a line, which the editor is then opened at.
  final bool asksForPart;

  /// Whether an accepted line offers its engagement: the feature is on, the
  /// person may issue, and the accepted revision is the one shown.
  bool _canFollow(WidgetRef ref) =>
      canIssue &&
      (quote.status == QuoteStatus.accepted || quote.status == QuoteStatus.converted) &&
      quote.decision?.revision == quote.shown?.revision &&
      MoneyViewData.gates(ref).serviceFulfilmentOn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = quoteCustomerNames(
      ref.watch(billingCustomersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).value ?? const [], // empty-ok: the name only labels the quote
    );
    final shown = quote.shown;
    return ListView(
      controller: scroll,
      padding: AppSpacing.mdAll,
      children: [
        if (said case final words?)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.md),
            child: RefusalWithSellerFacts(
              said: words,
              saidKey: const ValueKey('quote-said'),
              missing: missing,
              onFilled: onFilled,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (asksForPart) MissingWay(address: Routes.moneyQuoteEditMissing(quote.id), keyPrefix: 'quote'),
        QuoteSummaryCard(
          workspaceId: workspaceId,
          quote: quote,
          customer: names[quote.subjectId],
          // without the right to issue nothing can be pressed: the page says what comes next and who can
          next: canIssue
              ? null
              : quoteSteps(quote, ordersOn: MoneyViewData.gates(ref).salesOrdersOn).where((s) => s.writes).firstOrNull,
        ),
        CounterpartCard(
          workspaceId: workspaceId,
          kind: CounterpartKind.quote,
          documentId: quote.id,
          partyId: quote.subjectId,
          revision: quote.status == QuoteStatus.sent && quote.draft == null ? quote.current?.revision : null,
        ),
        if (shown != null) ...[
          const SizedBox(height: AppSpacing.md),
          QuoteLinesCard(
            quote: quote,
            shown: shown,
            workspaceId: workspaceId,
            canFollow: _canFollow(ref),
          ),
          if (quote.deposit case final deposit?) ...[
            const SizedBox(height: AppSpacing.md),
            QuoteDepositCard(deposit: deposit, keys: 'quote'),
          ],
          if (quote.status != QuoteStatus.cancelled && shown.lines.any((l) => l.suppliesGoods))
            SalesContributionSection(workspaceId: workspaceId, source: SalesContributionSource.quote, id: quote.id),
        ],
        // #4561 — an accepted quote's goods may leave before the invoice
        if (shown != null &&
            (quote.status == QuoteStatus.accepted || quote.status == QuoteStatus.converted) &&
            quote.decision?.revision == shown.revision &&
            MoneyViewData.gates(ref).goodsDeliveryOn) ...[
          const SizedBox(height: AppSpacing.md),
          GoodsDeliverySection(
            key: deliveriesKey,
            workspaceId: workspaceId,
            source: GoodsDeliverySource.quote,
            sourceId: quote.id,
            lines: goodsLinesOfQuote(shown.lines),
            // #4623 SO4 -- a quote with an order that stands delivers through its order
            canDeliver: canIssue && quote.status == QuoteStatus.accepted && !quote.invoicedFromOrder,
            sourceNumber: quote.reference ?? '',
            customer: () => SentInvoice(context, ref)
                .customerNamed(workspaceId, quote.subjectId, names[quote.subjectId] ?? ''),
            destinations: lineDestinations(shown.header.handover, shown.lines),
            canTrack: canIssue && MoneyViewData.gates(ref).salesOrdersOn,
          ),
        ],
        if (quote.revisions.length > 1) ...[
          const SizedBox(height: AppSpacing.md),
          QuoteRevisionsCard(quote: quote),
        ],
        if (quoteDocumentRevision(quote) != null) ...[
          const SizedBox(height: AppSpacing.md),
          QuoteDocumentCard(quote: quote, workspaceId: workspaceId),
        ],
      ],
    );
  }
}
