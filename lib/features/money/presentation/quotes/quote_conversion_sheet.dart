// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 3) -- invoicing an accepted quote, on the sheet every agreed
// document is invoiced with (invoice_from_document_sheet.dart): the invoice is
// made from the accepted revision, checked against what was accepted, issued
// once, and a lost answer is looked up in the quote.
import 'package:flutter/widgets.dart';

import '../../../../core/state/settled_value.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/customer_order_status.dart' show countGoods;
import '../../domain/customer_quote.dart';
import '../../domain/goods_delivery.dart';
import '../../domain/order_next_step.dart';
import '../../domain/previewed_document.dart';
import '../../providers/customer_quote_providers.dart';
import '../../providers/sales_list_providers.dart';
import '../orders/order_text.dart' show stillToDeliverText;
import '../standalone/invoice_from_document_sheet.dart';
import '../standalone/invoiced_goods.dart';
import 'quote_text.dart';

/// The conversion sheet of an accepted quote.
abstract final class QuoteConversion {
  /// Opens the sheet over [quote]; true when the quote was invoiced. [deliveries] are the ones made of its goods: the check
  /// says what is still to deliver. Without them (deliveries are off, or were not read) it says nothing of goods.
  static Future<bool> show(
    BuildContext context, {
    required String workspaceId,
    required CustomerQuote quote,
    List<GoodsDelivery>? deliveries,
  }) {
    final accepted = quote.revisions.firstWhere(
      (r) => r.revision == quote.decision?.revision,
      orElse: () => quote.revisions.last,
    );
    return showInvoiceFromDocument(
      context,
      InvoiceFromDocument(
        keys: 'quote-convert',
        documentId: quote.id,
        goods: goodsOfQuote(workspaceId: workspaceId, quoteId: quote.id, subjectId: quote.subjectId),
        terms: (workspaceId: workspaceId, profileId: accepted.paymentTermProfileId, memberId: quote.subjectId),
        words: (l10n) => InvoiceFromDocumentWords(
          title: quoteStepLabel(l10n, quote, SalesStep.invoice),
          intro: l10n.quoteConvertIntro,
          agreed: (amount) => [
            l10n.quoteConvertAccepted(amount),
            ?_stillToDeliver(l10n, accepted, deliveries),
          ].join('\n'),
          differs: l10n.quoteConvertDiffers,
          unreached: l10n.quoteUnreached,
        ),
        prepare: (ref, serviceDate, dueOn) => ref
            .read(customerQuoteCommandProvider)
            .prepareConversion(
              workspaceId,
              quote.id,
              serviceDate: serviceDate,
              dueOn: dueOn,
            ),
        issue: (ref, prep, requestId) => ref
            .read(customerQuoteCommandProvider)
            .convert(
              workspaceId,
              quote.id,
              draftRevision: prep.draftRevision,
              requestId: requestId,
              reviewedDigest: prep.contextChanged ? prep.reviewDigest : null,
            ),
        look: (ref, unknown) => ref
            .read(customerQuoteCommandProvider)
            .lookConverted(workspaceId, quote.id, unknown),
        documentOf: (prep) => prep.documentOf(accepted),
        deposit: (ref) =>
            ref.watch(customerQuoteProvider((workspaceId: workspaceId, quoteId: quote.id))).settled?.deposit,
        refusalText: (l10n, cause) =>
            cause is QuoteRefusal ? quoteRefusalText(l10n, cause) : null,
        settled: (ref) => ref
          ..invalidate(customerQuotePagesProvider)
          ..invalidate(
            customerQuoteProvider((
              workspaceId: workspaceId,
              quoteId: quote.id,
            )),
          ),
      ),
    );
  }

  /// What of the goods of [accepted] is left once the [deliveries] made are taken out; null when nothing is.
  static String? _stillToDeliver(AppLocalizations l10n, QuoteRevision accepted, List<GoodsDelivery>? deliveries) {
    if (deliveries == null) return null;
    final goods = deliverableLines(goodsLinesOfQuote(accepted.lines), deliveries);
    if (goods.every((line) => line.done)) return null;
    return stillToDeliverText(
      l10n,
      countGoods([
        for (final l in goods) (lineId: l.lineId, ordered: l.ordered, delivered: l.delivered, left: l.left),
      ], accepted.lines),
    );
  }
}
