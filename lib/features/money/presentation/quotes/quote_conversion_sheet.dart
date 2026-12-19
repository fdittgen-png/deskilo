// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 3) -- invoicing an accepted quote, on the sheet every agreed
// document is invoiced with (invoice_from_document_sheet.dart): the invoice is
// made from the accepted revision, checked against what was accepted, issued
// once, and a lost answer is looked up in the quote.
import 'package:flutter/widgets.dart';

import '../../domain/customer_quote.dart';
import '../../domain/previewed_document.dart';
import '../../providers/customer_quote_providers.dart';
import '../standalone/invoice_from_document_sheet.dart';
import 'quote_text.dart';

/// The conversion sheet of an accepted quote.
abstract final class QuoteConversion {
  /// Opens the sheet over [quote]; true when the quote was invoiced.
  static Future<bool> show(
    BuildContext context, {
    required String workspaceId,
    required CustomerQuote quote,
  }) {
    final accepted = quote.revisions.firstWhere(
      (r) => r.revision == quote.decision?.revision,
      orElse: () => quote.revisions.last,
    );
    return showInvoiceFromDocument(
      context,
      InvoiceFromDocument(
        keys: 'quote-convert',
        terms: (workspaceId: workspaceId, profileId: accepted.paymentTermProfileId, memberId: quote.subjectId),
        words: (l10n) => InvoiceFromDocumentWords(
          title: l10n.quoteConvert,
          intro: l10n.quoteConvertIntro,
          agreed: l10n.quoteConvertAccepted,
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
        refusalText: (l10n, cause) =>
            cause is QuoteRefusal ? quoteRefusalText(l10n, cause) : null,
        settled: (ref) => ref
          ..invalidate(customerQuotesProvider(workspaceId))
          ..invalidate(
            customerQuoteProvider((
              workspaceId: workspaceId,
              quoteId: quote.id,
            )),
          ),
      ),
    );
  }
}
